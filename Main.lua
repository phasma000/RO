--[[ SpectreHub main — RoSiege-style ESP/Sound/Skin/FOV + SpectreHub UI ]]
print("[SpectreMain] starting")

local UI_URL = "https://raw.githubusercontent.com/phasma000/RO/refs/heads/main/ui.lua"

local ok, err = pcall(function()
    local src = game:HttpGet(UI_URL)
    if type(src) ~= "string" then error("HttpGet returned: " .. type(src)) end
    print("[SpectreMain] UI source length:", #src)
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
local HS = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local LP = Players.LocalPlayer
local CG = game:FindFirstChild("CoreGui") or LP:WaitForChild("PlayerGui")
local Camera = workspace.CurrentCamera

local CombatFolder = RS:WaitForChild("Combat")
local BodyIndex = require(CombatFolder:WaitForChild("BodyIndex"))
local Rules = require(CombatFolder:WaitForChild("Rules"))
local STUDS_PER_METRE = Rules.StudsPerMetre or 4

local isTouch = UIS.TouchEnabled
local isGamepad = UIS.GamepadEnabled
local MODE = (_G.SpectreUI and _G.SpectreUI.mode) or "FFA"
local function isRanked() return MODE == "Ranked" end

-- TEAM
local teamSetCache = {}
local function getTeamSet(side)
    if side ~= 1 and side ~= 2 then return nil end
    local cached = teamSetCache[side]
    local raw = workspace:GetAttribute("OV_T" .. side)
    if cached and cached.raw == raw then return cached.set end
    local set = nil
    if type(raw) == "string" then
        local ok, arr = pcall(HS.JSONDecode, HS, raw)
        if ok and type(arr) == "table" then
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
    teamSetCache[side] = { raw = raw, set = set }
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
local function isAlly(model)
    local owner = BodyIndex.ownerOf(model)
    if not owner or owner == LP then return true end
    local side = getMySide()
    if not side then return false end
    local set = getTeamSet(side)
    if not set then return false end
    return set[owner.UserId] == true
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

-- HELPERS
local function getCam()
    local c = workspace.CurrentCamera
    if c and c:IsA("Camera") then return c end
    return nil
end
local function getBody(model)
    local hum = model:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return nil end
    return hum
end
local function getHead(model)
    local ok, head = pcall(Rules.Head, model)
    if ok and head then return head end
    local hn = model:GetAttribute("HN")
    if hn then
        local h = model:FindFirstChild(hn, true)
        if h and h:IsA("BasePart") then return h end
    end
    return model:FindFirstChild("Head")
end
local function getAimPart(model, partName)
    if partName == "Head" then return getHead(model)
    elseif partName == "Torso" then
        return model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso") or model.PrimaryPart
    elseif partName == "Root" then
        return model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
    end
    return getHead(model)
end

local function canonical_uid(model)
    if BodyIndex and BodyIndex.idOf then
        local ok, id = pcall(BodyIndex.idOf, model)
        if ok and type(id) == "number" and id > 0 then return id end
    end
    local a = model:GetAttribute("UserId")
    return type(a) == "number" and a or nil
end

local trackedModels = {}
for _, m in ipairs(game:GetService("CollectionService"):GetTagged("Animated3P")) do
    if m:IsA("Model") then trackedModels[m] = true end
end
game:GetService("CollectionService"):GetInstanceAddedSignal("Animated3P"):Connect(function(m)
    if m:IsA("Model") then trackedModels[m] = true end
end)
game:GetService("CollectionService"):GetInstanceRemovedSignal("Animated3P"):Connect(function(m) trackedModels[m] = nil end)

local function eachTarget(callback, includeAllies)
    local folder = BodyIndex.folder()
    if folder then
        for _, model in ipairs(folder:GetChildren()) do
            if model:IsA("Model") then
                local hum = getBody(model)
                if hum then
                    local owner = BodyIndex.ownerOf(model)
                    if owner ~= LP then
                        local ally = isAlly(model)
                        if not ally or includeAllies then
                            callback(model, hum, ally)
                        end
                    end
                end
            end
        end
    else
        for m in pairs(trackedModels) do
            if m:IsA("Model") then
                local hum = getBody(m)
                if hum then
                    local ally = isAlly(m)
                    if not ally or includeAllies then callback(m, hum, ally) end
                end
            end
        end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and p.Character then
                local hum = getBody(p.Character)
                if hum then callback(p.Character, hum, isTeammate(p)) end
            end
        end
    end
end

local visParams = RaycastParams.new()
visParams.FilterType = Enum.RaycastFilterType.Exclude
visParams.RespectCanCollide = false
local function isVisible(model, part)
    local origin = Camera.CFrame.Position
    local delta = part.Position - origin
    visParams.FilterDescendantsInstances = { model }
    local hit = workspace:Raycast(origin, delta, visParams)
    if not hit then return true end
    if hit.Instance == part then return true end
    local anc = hit.Instance:FindFirstAncestorOfClass("Model")
    return anc == model
end

local R6_PARTS = { "Head", "Torso", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }
local function bodyBounds(model)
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
    local head = getHead(model)
    local torso = model:FindFirstChild("Torso")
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

local FogDB = {}
task.defer(function()
    local FU = CombatFolder:WaitForChild("FogUpdate", 10)
    if FU then
        FU.OnClientEvent:Connect(function(...)
            local a = table.pack(...)
            local uid, cf, _, vel = a[1], a[2], a[3], a[4]
            if type(uid) == "number" and typeof(cf) == "CFrame" then
                FogDB[uid] = { pos = cf.Position,
                    vel = typeof(vel) == "Vector3" and vel or Vector3.zero,
                    time = workspace.DistributedGameTime, lastSeen = tick() }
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

local function plausible(cam, p)
    if not p then return false end
    local c = cam.CFrame.Position
    return (p - c).Magnitude < 1500 and math.abs(p.Y - c.Y) < 300
end

local function getModelForUser(uid)
    local folder = BodyIndex.folder()
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if m:IsA("Model") then
                local o = BodyIndex.ownerOf(m)
                if o and o.UserId == uid then return m end
            end
        end
    end
    for m in pairs(trackedModels) do
        if canonical_uid(m) == uid then return m end
    end
    return nil
end

local function collectTargets(allowFog)
    local cam = getCam()
    local list, seen = {}, {}
    if not cam then return list end
    local function add(uid, model, player)
        if not uid or seen[uid] or uid == LP.UserId then return end
        local hum = model and model:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health <= 0 then return end
        local aim
        if model then
            local part = getAimPart(model, Config.AimPart)
            if part and part:IsA("BasePart") then
                aim = part.Position
                if not plausible(cam, aim) then aim = nil end
            end
            if not aim then
                local h = getHead(model)
                if h and h:IsA("BasePart") and plausible(cam, h.Position) then aim = h.Position end
            end
        end
        if not aim and allowFog then
            local d = FogDB[uid]
            if d and tick() - d.lastSeen < 4 then
                local el = math.clamp(workspace.DistributedGameTime - d.time, 0, 0.4)
                local p = d.pos + d.vel * el + Vector3.new(0, 1.5, 0)
                if plausible(cam, p) then aim = p end
            end
        end
        if aim then
            seen[uid] = true
            table.insert(list, { uid = uid, aim = aim, model = model,
                teammate = isTeammate(player), player = player })
        end
    end
    eachTarget(function(model, hum, ally)
        local owner = BodyIndex.ownerOf(model)
        local uid = canonical_uid(model) or (owner and owner.UserId) or model
        add(uid, model, owner)
    end, true)
    if allowFog ~= false then
        for uid in pairs(FogDB) do
            if not seen[uid] then
                add(uid, getModelForUser(uid), Players:GetPlayerByUserId(uid))
            end
        end
    end
    return list
end
local function filterTeam(list, tc)
    if not tc then return list end
    local out = {}
    for _, t in ipairs(list) do if not t.teammate then table.insert(out, t) end end
    return out
end

-- DRAWING
local hasDrawing = pcall(function() return Drawing and Drawing.new end)
local function newDrawing(kind, props)
    if not hasDrawing then return nil end
    local ok, d = pcall(function() return Drawing.new(kind) end)
    if not ok or not d then return nil end
    if props then
        for k, v in pairs(props) do pcall(function() d[k] = v end) end
    end
    return d
end

-- FOV CIRCLES (Drawing — never blocks camera input)
local fovAimbot = newDrawing("Circle", { Thickness = 2, NumSides = 64, Filled = false, Visible = false })
local fovSilent = newDrawing("Circle", { Thickness = 2, NumSides = 64, Filled = false, Visible = false })
local statAimbot = newDrawing("Text", { Size = 14, Center = true, Outline = true, Visible = false })
local statSilent = newDrawing("Text", { Size = 14, Center = true, Outline = true, Visible = false })

local fovDrag = nil
local lastDragPos = nil
UIS.InputBegan:Connect(function(inp, gp)
    if gp or not Config.FOVMoveable then return end
    if inp.UserInputType ~= Enum.UserInputType.Touch
        and inp.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
    local cam = getCam()
    if not cam then return end
    local center = cam.ViewportSize / 2
    local p = inp.Position
    local function near(offset, radius)
        local c = center + offset
        local d = (Vector2.new(p.X, p.Y) - c).Magnitude
        return math.abs(d - radius) <= 30
    end
    if Config.AimbotShowFOV and Config.Aimbot and near(Config.AimbotFOVOffset, Config.AimbotFOV) then
        fovDrag = "Aimbot"
        lastDragPos = Vector2.new(p.X, p.Y)
        return
    end
    if Config.SilentShowFOV and Config.SilentAim and near(Config.SilentFOVOffset, Config.SilentFOV) then
        fovDrag = "Silent"
        lastDragPos = Vector2.new(p.X, p.Y)
    end
end)
UIS.InputChanged:Connect(function(inp)
    if not fovDrag then return end
    local delta
    if inp.UserInputType == Enum.UserInputType.MouseMovement then
        delta = inp.Delta
    elseif inp.UserInputType == Enum.UserInputType.Touch then
        local cur = Vector2.new(inp.Position.X, inp.Position.Y)
        if lastDragPos then delta = cur - lastDragPos end
        lastDragPos = cur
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
        lastDragPos = nil
    end
end)

-- SOUND ESP (RoSiege watcher, no stacking)
local soundEvents = {}
local soundPool = {}
local soundWatchConns = {}
local soundLastRec = setmetatable({}, { __mode = "k" })

local function soundLabel(name)
    local n = string.lower(name)
    if string.find(n, "running") then return "Footsteps" end
    if string.find(n, "gunfxshot") then return "Gunshot" end
    if string.find(n, "flyby") then return "Flyby" end
    if string.find(n, "climb") then return "Climbing" end
    if string.find(n, "died") then return "Death" end
    if string.find(n, "landing") then return "Landing" end
    if string.find(n, "jumping") then return "Jump" end
    return string.sub(name, 1, 16)
end

local function recordSound(snd, minGap)
    if not snd.Playing then return end
    local muted = snd.Volume < 0.05
    if muted and not Config.SoundThroughFog then return end
    local parent = snd.Parent
    local pos
    if parent and parent:IsA("BasePart") then pos = parent.Position
    elseif parent and parent:IsA("Attachment") then pos = parent.WorldPosition
    elseif parent and parent:IsA("Model") then
        local pp = parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart")
        pos = pp and pp.Position or nil
    end
    if not pos then return end
    local now = os.clock()
    if soundLastRec[snd] and (now - soundLastRec[snd]) < (minGap or 0.75) then return end
    soundLastRec[snd] = now
    local label = soundLabel(snd.Name)
    if muted then label = label .. " (fog)" end
    table.insert(soundEvents, { pos = pos, at = now, label = label })
    if #soundEvents > 40 then table.remove(soundEvents, 1) end
end

local function watchSound(snd)
    if soundWatchConns[snd] then return end
    local conns = {}
    local check = function() recordSound(snd) end
    pcall(function()
        conns[1] = snd:GetPropertyChangedSignal("Playing"):Connect(check)
        conns[2] = snd:GetPropertyChangedSignal("Volume"):Connect(check)
    end)
    soundWatchConns[snd] = conns
end

task.defer(function()
    task.wait(0.5)
    local ok, list = pcall(function() return workspace:GetDescendants() end)
    if not ok or not list then return end
    for i = 1, #list do
        local d = list[i]
        if d:IsA("Sound") then pcall(watchSound, d) end
        if i % 1000 == 0 then task.wait() end
    end
end)
workspace.DescendantAdded:Connect(function(d)
    if d:IsA("Sound") then pcall(watchSound, d) end
end)
task.defer(function()
    while task.wait(0.4) do
        if not Config.SoundESP then continue end
        for snd in soundWatchConns do
            pcall(function()
                if snd.Playing and (snd.Volume >= 0.05 or Config.SoundThroughFog) then
                    local n = string.lower(snd.Name)
                    if string.find(n, "running", 1, true) or string.find(n, "climb", 1, true)
                        or string.find(n, "swim", 1, true) then
                        recordSound(snd, 0.4)
                    end
                end
            end)
        end
    end
end)

-- ESP POOLS (RoSiege style)
local espPool = {}
local neonSaved = {}
local lklEntries = {}
local lklPool = {}
local lklArrowPool = {}
local seenModels = {}

local function poolFor(model)
    local pool = espPool[model]
    if not pool then
        pool = {
            box     = newDrawing("Square", { Thickness = 1, Filled = false, Visible = false }),
            name    = newDrawing("Text",   { Size = 14, Center = true, Outline = true, Visible = false }),
            dist    = newDrawing("Text",   { Size = 12, Center = true, Outline = true, Visible = false }),
            wpn     = newDrawing("Text",   { Size = 12, Center = true, Outline = true, Visible = false }),
            hpBg    = newDrawing("Square", { Thickness = 1, Filled = true, Visible = false }),
            hpFill  = newDrawing("Square", { Thickness = 1, Filled = true, Visible = false }),
            tracer  = newDrawing("Line",   { Thickness = 1, Visible = false }),
            arrow   = newDrawing("Triangle", { Thickness = 1, Filled = true, Visible = false }),
            corner  = {},
            skeleton = {},
        }
        espPool[model] = pool
    end
    return pool
end

local function releasePool(model)
    local pool = espPool[model]
    if not pool then return end
    for _, key in ipairs({ "box", "name", "dist", "wpn", "hpBg", "hpFill", "tracer", "arrow" }) do
        if pool[key] then pcall(function() pool[key]:Remove() end) end
    end
    for _, group in ipairs({ "corner", "skeleton" }) do
        for _, d in ipairs(pool[group] or {}) do pcall(function() d:Remove() end) end
    end
    espPool[model] = nil
end

local function restoreNeon(model)
    local saved = neonSaved[model]
    if not saved then return end
    for part, orig in pairs(saved) do
        if part and part.Parent then
            pcall(function()
                part.Material = orig.mat
                part.Color = orig.col
            end)
        end
    end
    neonSaved[model] = nil
end

local function updateNeon(model, color)
    if not Config.Chams then
        restoreNeon(model)
        return
    end
    local saved = neonSaved[model]
    if not saved then
        saved = {}
        neonSaved[model] = saved
    end
    for _, p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then
            local orig = saved[p]
            if not orig then
                orig = { mat = p.Material, col = p.Color }
                saved[p] = orig
            end
            pcall(function()
                p.Material = Enum.Material.Neon
                p.Color = color
            end)
        end
    end
end

local function drawArrowAt(pool, worldPos, color, vp, center)
    if not pool then return end
    local vpPos = Camera:WorldToViewportPoint(worldPos)
    local dir = Vector2.new(vpPos.X, vpPos.Y) - center
    if vpPos.Z < 0 then dir = -dir end
    local dx, dy = dir.X, dir.Y
    if math.abs(dx) < 1 then dx = 1 end
    if math.abs(dy) < 1 then dy = 1 end
    local margin = 46
    local scale = math.min((center.X - margin) / math.abs(dx), (center.Y - margin) / math.abs(dy))
    local tipX, tipY = center.X + dx * scale, center.Y + dy * scale
    local ang = math.atan2(dy, dx)
    local size = 11
    local a1, a2 = ang + math.rad(150), ang - math.rad(150)
    pool.PointA = Vector2.new(tipX, tipY)
    pool.PointB = Vector2.new(tipX + math.cos(a1) * size, tipY + math.sin(a1) * size)
    pool.PointC = Vector2.new(tipX + math.cos(a2) * size, tipY + math.sin(a2) * size)
    pool.Color = color
    pool.Visible = true
end

local function onScreenVp(p, vp)
    return p.Z > 0 and p.X > -64 and p.X < vp.X + 64 and p.Y > -64 and p.Y < vp.Y + 64
end

-- ESP + SOUND + LKL render (RoSiege logic)
local function espStep()
    local vp = Camera.ViewportSize
    local center = vp / 2
    local now = os.clock()

    if not Config.ESP then
        for model, pool in pairs(espPool) do
            if pool.box then pool.box.Visible = false end
            if pool.name then pool.name.Visible = false end
            if pool.dist then pool.dist.Visible = false end
            if pool.wpn then pool.wpn.Visible = false end
            if pool.hpBg then pool.hpBg.Visible = false end
            if pool.hpFill then pool.hpFill.Visible = false end
            if pool.tracer then pool.tracer.Visible = false end
            if pool.arrow then pool.arrow.Visible = false end
            for _, ln in ipairs(pool.corner) do ln.Visible = false end
            for _, ln in ipairs(pool.skeleton) do ln.Visible = false end
        end
        if Config.Chams then
            eachTarget(function(model, hum, ally)
                updateNeon(model, ally and Config.AllyColor or Config.ChamsColor)
            end, Config.ShowAllies)
            for model in pairs(neonSaved) do
                if not model.Parent then restoreNeon(model) end
            end
        else
            for model in pairs(neonSaved) do restoreNeon(model) end
        end
        for _, pool in pairs(lklPool) do
            if pool.box then pool.box.Visible = false end
            if pool.name then pool.name.Visible = false end
            if pool.dist then pool.dist.Visible = false end
            if pool.hpBg then pool.hpBg.Visible = false end
            if pool.hpFill then pool.hpFill.Visible = false end
            if pool.tracer then pool.tracer.Visible = false end
            for _, ln in ipairs(pool.corner) do ln.Visible = false end
            for _, ln in ipairs(pool.skeleton) do ln.Visible = false end
        end
        for _, arrow in pairs(lklArrowPool) do arrow.Visible = false end
        if not Config.SoundESP then
            for _, pool in ipairs(soundPool) do
                pool.circ.Visible = false
                pool.txt.Visible = false
            end
        end
        table.clear(seenModels)
        return
    end

    table.clear(seenModels)

    for model in pairs(espPool) do
        if not model.Parent then
            releasePool(model)
            restoreNeon(model)
        end
    end

    local alive = {}

    eachTarget(function(model, hum, ally)
        local owner = BodyIndex.ownerOf(model)
        local hrp = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
            or model:FindFirstChild("Torso")
        if not hrp then return end

        seenModels[model] = true
        local entry = lklEntries[model]
        if not entry then
            entry = { pos = hrp.Position, at = now, name = owner and owner.DisplayName or model.Name }
            lklEntries[model] = entry
        end
        entry.pos = hrp.Position
        entry.at = now
        local lklMinY, lklMaxY = bodyBounds(model)
        if lklMinY then
            entry.botY = lklMinY
            entry.topY = lklMaxY
        end
        if Config.Skeleton then entry.joints = skeletonJoints(model) end

        local boxC = ally and Config.AllyColor or Config.ESPColor
        local nameC = ally and Config.AllyColor or Config.ESPColor
        local distC = ally and Config.AllyColor or Config.ESPColor
        local wpnC = ally and Config.AllyColor or Config.ESPColor
        local tracC = ally and Config.AllyColor or Config.ESPColor
        local skelC = ally and Config.AllyColor or Config.SkeletonColor
        local arrowC = ally and Config.AllyColor or Config.ArrowColor

        local _, onScreen = Camera:WorldToViewportPoint(hrp.Position)
        local pool = poolFor(model)

        if not onScreen then
            if Config.OffscreenArrows and pool.arrow then
                drawArrowAt(pool.arrow, hrp.Position, arrowC, vp, center)
            elseif pool.arrow then
                pool.arrow.Visible = false
            end
            return
        end
        if pool.arrow then pool.arrow.Visible = false end

        local dist = (Camera.CFrame.Position - hrp.Position).Magnitude
        local distM = dist / STUDS_PER_METRE
        if distM > Config.ESPMaxDist then return end

        local minY, maxY = bodyBounds(model)
        if not minY then return end

        local topVp = Camera:WorldToViewportPoint(Vector3.new(hrp.Position.X, maxY, hrp.Position.Z))
        local botVp = Camera:WorldToViewportPoint(Vector3.new(hrp.Position.X, minY, hrp.Position.Z))

        local boxH = math.abs(botVp.Y - topVp.Y)
        if boxH < 4 then return end
        local boxW = boxH * 0.62
        local cx = (topVp.X + botVp.X) / 2
        local cy = (topVp.Y + botVp.Y) / 2
        local x0, y0 = cx - boxW / 2, cy - boxH / 2

        alive[model] = true
        updateNeon(model, ally and Config.AllyColor or Config.ChamsColor)

        if Config.ESP and pool.box then
            if Config.BoxStyle == "Corner" then
                pool.box.Visible = false
                local cl = math.min(boxW, boxH) * 0.25
                while #pool.corner < 8 do
                    pool.corner[#pool.corner + 1] = newDrawing("Line", { Thickness = 1, Visible = false })
                end
                local corners = {
                    { x0, y0, x0 + cl, y0 }, { x0, y0, x0, y0 + cl },
                    { x0 + boxW, y0, x0 + boxW - cl, y0 }, { x0 + boxW, y0, x0 + boxW, y0 + cl },
                    { x0, y0 + boxH, x0 + cl, y0 + boxH }, { x0, y0 + boxH, x0, y0 + boxH - cl },
                    { x0 + boxW, y0 + boxH, x0 + boxW - cl, y0 + boxH },
                    { x0 + boxW, y0 + boxH, x0 + boxW, y0 + boxH - cl },
                }
                for i = 1, 8 do
                    local c = corners[i]
                    local ln = pool.corner[i]
                    if ln then
                        ln.From = Vector2.new(c[1], c[2])
                        ln.To = Vector2.new(c[3], c[4])
                        ln.Color = boxC
                        ln.Visible = true
                    end
                end
            else
                for _, ln in ipairs(pool.corner) do ln.Visible = false end
                pool.box.Size = Vector2.new(boxW, boxH)
                pool.box.Position = Vector2.new(x0, y0)
                pool.box.Color = boxC
                pool.box.Visible = true
            end
        else
            if pool.box then pool.box.Visible = false end
            for _, ln in ipairs(pool.corner) do ln.Visible = false end
        end

        local maxHP = math.max(hum.MaxHealth, (Rules.HealthFor and Rules.HealthFor(hum)) or 0, 100)
        local frac = math.clamp(hum.Health / maxHP, 0, 1)
        if Config.ESPHealth and pool.hpBg and pool.hpFill then
            local barW = 3
            pool.hpBg.Size = Vector2.new(barW, boxH)
            pool.hpBg.Position = Vector2.new(x0 - barW - 3, y0)
            pool.hpBg.Color = Color3.fromRGB(10, 10, 10)
            pool.hpBg.Transparency = 0.35
            pool.hpBg.Visible = true
            pool.hpFill.Size = Vector2.new(barW, boxH * frac)
            pool.hpFill.Position = Vector2.new(x0 - barW - 3, y0 + boxH * (1 - frac))
            pool.hpFill.Color = Color3.fromRGB(math.floor(255 * (1 - frac)), math.floor(255 * frac), 0)
            pool.hpFill.Visible = true
        else
            if pool.hpBg then pool.hpBg.Visible = false end
            if pool.hpFill then pool.hpFill.Visible = false end
        end

        local labelY = y0 - 16
        if Config.ESPName and pool.name then
            pool.name.Text = owner and owner.DisplayName or model.Name
            pool.name.Position = Vector2.new(cx, labelY)
            pool.name.Color = nameC
            pool.name.Visible = true
            labelY = labelY - 15
        elseif pool.name then
            pool.name.Visible = false
        end
        if Config.ESPWeapon and pool.wpn then
            local wpn = model:GetAttribute("Weapon3P") or model:GetAttribute("Weapon")
            pool.wpn.Text = wpn and tostring(wpn) or ""
            pool.wpn.Position = Vector2.new(cx, labelY)
            pool.wpn.Color = wpnC
            pool.wpn.Visible = wpn ~= nil
        elseif pool.wpn then
            pool.wpn.Visible = false
        end
        if Config.ESPDistance and pool.dist then
            pool.dist.Text = string.format("%dm", distM)
            pool.dist.Position = Vector2.new(cx, y0 + boxH + 2)
            pool.dist.Color = distC
            pool.dist.Visible = true
        elseif pool.dist then
            pool.dist.Visible = false
        end
        if Config.ESPTracers and pool.tracer then
            pool.tracer.From = Vector2.new(center.X, vp.Y)
            pool.tracer.To = Vector2.new(cx, y0 + boxH)
            pool.tracer.Color = tracC
            pool.tracer.Visible = true
        elseif pool.tracer then
            pool.tracer.Visible = false
        end

        if Config.Skeleton then
            local joints = skeletonJoints(model)
            local lines = pool.skeleton
            if joints then
                while #lines < #joints do
                    lines[#lines + 1] = newDrawing("Line", { Thickness = Config.SkeletonThickness, Visible = false })
                end
                for i = 1, #joints do
                    local a = Camera:WorldToViewportPoint(joints[i][1])
                    local b = Camera:WorldToViewportPoint(joints[i][2])
                    local ln = lines[i]
                    if ln then
                        if onScreenVp(a, vp) or onScreenVp(b, vp) then
                            ln.From = Vector2.new(a.X, a.Y)
                            ln.To = Vector2.new(b.X, b.Y)
                            ln.Color = skelC
                            ln.Thickness = Config.SkeletonThickness
                            ln.Visible = true
                        else
                            ln.Visible = false
                        end
                    end
                end
                for i = #joints + 1, #lines do lines[i].Visible = false end
            else
                for _, ln in ipairs(lines) do ln.Visible = false end
            end
        else
            for _, ln in ipairs(pool.skeleton) do ln.Visible = false end
        end
    end, Config.ShowAllies)

    -- Last Known Location
    local expiredLkl = {}
    for model, entry in pairs(lklEntries) do
        local expired = (now - entry.at) > Config.LKLDuration
        if expired then
            table.insert(expiredLkl, model)
            local pool = lklPool[model]
            if pool then
                for _, key in ipairs({ "box", "name", "dist", "hpBg", "hpFill", "tracer" }) do
                    if pool[key] then pcall(function() pool[key]:Remove() end) end
                end
                for _, group in ipairs({ "corner", "skeleton" }) do
                    for _, d in ipairs(pool[group] or {}) do pcall(function() d:Remove() end) end
                end
                lklPool[model] = nil
            end
            local arrow = lklArrowPool[model]
            if arrow then pcall(function() arrow:Remove() end); lklArrowPool[model] = nil end
        elseif Config.LKL and not seenModels[model] and entry.topY then
            local pool = lklPool[model]
            if not pool then
                pool = {
                    box = newDrawing("Square", { Thickness = 1, Filled = false, Visible = false }),
                    name = newDrawing("Text", { Size = 14, Center = true, Outline = true, Visible = false }),
                    dist = newDrawing("Text", { Size = 12, Center = true, Outline = true, Visible = false }),
                    hpBg = newDrawing("Square", { Thickness = 1, Filled = true, Visible = false }),
                    hpFill = newDrawing("Square", { Thickness = 1, Filled = true, Visible = false }),
                    tracer = newDrawing("Line", { Thickness = 1, Visible = false }),
                    corner = {},
                    skeleton = {},
                }
                lklPool[model] = pool
            end

            local topVp = Camera:WorldToViewportPoint(Vector3.new(entry.pos.X, entry.topY, entry.pos.Z))
            local botVp = Camera:WorldToViewportPoint(Vector3.new(entry.pos.X, entry.botY, entry.pos.Z))
            local boxH = math.abs(botVp.Y - topVp.Y)
            local onScreen = topVp.Z > 0 or botVp.Z > 0

            if boxH >= 4 and onScreen then
                local boxW = boxH * 0.62
                local cx = (topVp.X + botVp.X) / 2
                local x0, y0 = cx - boxW / 2, (topVp.Y + botVp.Y) / 2 - boxH / 2

                if Config.ESP and pool.box then
                    if Config.BoxStyle == "Corner" then
                        pool.box.Visible = false
                        local cl = math.min(boxW, boxH) * 0.25
                        while #pool.corner < 8 do
                            pool.corner[#pool.corner + 1] = newDrawing("Line", { Thickness = 1, Visible = false })
                        end
                        local corners = {
                            { x0, y0, x0 + cl, y0 }, { x0, y0, x0, y0 + cl },
                            { x0 + boxW, y0, x0 + boxW - cl, y0 }, { x0 + boxW, y0, x0 + boxW, y0 + cl },
                            { x0, y0 + boxH, x0 + cl, y0 + boxH }, { x0, y0 + boxH, x0, y0 + boxH - cl },
                            { x0 + boxW, y0 + boxH, x0 + boxW - cl, y0 + boxH },
                            { x0 + boxW, y0 + boxH, x0 + boxW, y0 + boxH - cl },
                        }
                        for i = 1, 8 do
                            local c = corners[i]
                            local ln = pool.corner[i]
                            if ln then
                                ln.From = Vector2.new(c[1], c[2])
                                ln.To = Vector2.new(c[3], c[4])
                                ln.Color = Config.LKLColor
                                ln.Visible = true
                            end
                        end
                    else
                        for _, ln in ipairs(pool.corner) do ln.Visible = false end
                        pool.box.Size = Vector2.new(boxW, boxH)
                        pool.box.Position = Vector2.new(x0, y0)
                        pool.box.Color = Config.LKLColor
                        pool.box.Visible = true
                    end
                else
                    if pool.box then pool.box.Visible = false end
                    for _, ln in ipairs(pool.corner) do ln.Visible = false end
                end

                if Config.ESPHealth and pool.hpBg and pool.hpFill then
                    local frac = entry.hpFrac or 1
                    local barW = 3
                    pool.hpBg.Size = Vector2.new(barW, boxH)
                    pool.hpBg.Position = Vector2.new(x0 - barW - 3, y0)
                    pool.hpBg.Color = Color3.fromRGB(10, 10, 10)
                    pool.hpBg.Transparency = 0.35
                    pool.hpBg.Visible = true
                    pool.hpFill.Size = Vector2.new(barW, boxH * frac)
                    pool.hpFill.Position = Vector2.new(x0 - barW - 3, y0 + boxH * (1 - frac))
                    pool.hpFill.Color = Color3.fromRGB(math.floor(255 * (1 - frac)), math.floor(255 * frac), 0)
                    pool.hpFill.Visible = true
                else
                    if pool.hpBg then pool.hpBg.Visible = false end
                    if pool.hpFill then pool.hpFill.Visible = false end
                end

                if Config.ESPName and pool.name then
                    pool.name.Text = string.format("%s %.0fs", entry.name, now - entry.at)
                    pool.name.Position = Vector2.new(cx, y0 - 16)
                    pool.name.Color = Config.LKLColor
                    pool.name.Visible = true
                elseif pool.name then pool.name.Visible = false end

                if Config.ESPDistance and pool.dist then
                    local distM = (Camera.CFrame.Position - entry.pos).Magnitude / STUDS_PER_METRE
                    pool.dist.Text = string.format("%dm", distM)
                    pool.dist.Position = Vector2.new(cx, y0 + boxH + 2)
                    pool.dist.Color = Config.LKLColor
                    pool.dist.Visible = true
                elseif pool.dist then pool.dist.Visible = false end

                if Config.ESPTracers and pool.tracer then
                    pool.tracer.From = Vector2.new(vp.X / 2, vp.Y)
                    pool.tracer.To = Vector2.new(cx, y0 + boxH)
                    pool.tracer.Color = Config.LKLColor
                    pool.tracer.Visible = true
                elseif pool.tracer then pool.tracer.Visible = false end

                if Config.Skeleton and entry.joints then
                    local lines = pool.skeleton
                    while #lines < #entry.joints do
                        lines[#lines + 1] = newDrawing("Line", { Thickness = Config.SkeletonThickness, Visible = false })
                    end
                    for i = 1, #entry.joints do
                        local a = Camera:WorldToViewportPoint(entry.joints[i][1])
                        local b = Camera:WorldToViewportPoint(entry.joints[i][2])
                        local ln = lines[i]
                        if ln then
                            if onScreenVp(a, vp) or onScreenVp(b, vp) then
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
                    for i = #entry.joints + 1, #lines do lines[i].Visible = false end
                else
                    for _, ln in ipairs(pool.skeleton) do ln.Visible = false end
                end
            else
                if pool.box then pool.box.Visible = false end
                if pool.name then pool.name.Visible = false end
                if pool.dist then pool.dist.Visible = false end
                if pool.hpBg then pool.hpBg.Visible = false end
                if pool.hpFill then pool.hpFill.Visible = false end
                if pool.tracer then pool.tracer.Visible = false end
                for _, ln in ipairs(pool.corner) do ln.Visible = false end
                for _, ln in ipairs(pool.skeleton) do ln.Visible = false end
            end
        else
            local pool = lklPool[model]
            if pool then
                if pool.box then pool.box.Visible = false end
                if pool.name then pool.name.Visible = false end
                if pool.dist then pool.dist.Visible = false end
                if pool.hpBg then pool.hpBg.Visible = false end
                if pool.hpFill then pool.hpFill.Visible = false end
                if pool.tracer then pool.tracer.Visible = false end
                for _, ln in ipairs(pool.corner) do ln.Visible = false end
                for _, ln in ipairs(pool.skeleton) do ln.Visible = false end
            end
        end

        local arrow = lklArrowPool[model]
        if Config.OffscreenArrows and not expired and not seenModels[model] then
            if not arrow then
                arrow = newDrawing("Triangle", { Thickness = 1, Filled = true, Visible = false })
                lklArrowPool[model] = arrow
            end
            local sp, on = Camera:WorldToViewportPoint(entry.pos)
            if not on and sp.Z ~= 0 then
                drawArrowAt(arrow, entry.pos, Config.LKLColor, vp, center)
            elseif arrow then
                arrow.Visible = false
            end
        elseif arrow then
            arrow.Visible = false
        end
    end
    for _, model in ipairs(expiredLkl) do
        lklEntries[model] = nil
    end

    -- Sound events drawing
    local slotIndex = 0
    if Config.SoundESP then
        for _, ev in ipairs(soundEvents) do
            local age = now - ev.at
            if age <= Config.SoundDuration then
                slotIndex = slotIndex + 1
                if slotIndex > 24 then break end
                local pool = soundPool[slotIndex]
                if not pool then
                    pool = {
                        circ = newDrawing("Circle", { Thickness = 1, Filled = false, NumSides = 24, Radius = 9, Visible = false }),
                        txt = newDrawing("Text", { Size = 12, Center = true, Outline = true, Visible = false }),
                    }
                    soundPool[slotIndex] = pool
                end
                local sp, on = Camera:WorldToViewportPoint(ev.pos)
                if on and sp.Z > 0 and pool.circ and pool.txt then
                    pool.circ.Position = Vector2.new(sp.X, sp.Y)
                    pool.circ.Radius = 9
                    pool.circ.Color = Config.SoundColor
                    pool.circ.Visible = true
                    pool.txt.Text = string.format("%s %.0fs", ev.label, age)
                    pool.txt.Position = Vector2.new(sp.X, sp.Y - 16)
                    pool.txt.Color = Config.SoundColor
                    pool.txt.Visible = true
                else
                    if pool.circ then pool.circ.Visible = false end
                    if pool.txt then pool.txt.Visible = false end
                end
            end
        end
    end
    for i = slotIndex + 1, #soundPool do
        local pool = soundPool[i]
        if pool then
            if pool.circ then pool.circ.Visible = false end
            if pool.txt then pool.txt.Visible = false end
        end
    end

    for model, pool in pairs(espPool) do
        if not alive[model] then
            if pool.box then pool.box.Visible = false end
            if pool.name then pool.name.Visible = false end
            if pool.dist then pool.dist.Visible = false end
            if pool.wpn then pool.wpn.Visible = false end
            if pool.hpBg then pool.hpBg.Visible = false end
            if pool.hpFill then pool.hpFill.Visible = false end
            if pool.tracer then pool.tracer.Visible = false end
            if pool.arrow then pool.arrow.Visible = false end
            for _, ln in ipairs(pool.corner) do ln.Visible = false end
            for _, ln in ipairs(pool.skeleton) do ln.Visible = false end
        end
    end
end

-- FOV drawing (Drawing, no input block) + follow target
local function fovStep()
    if not hasDrawing then return end
    local cam = getCam()
    if not cam then return end
    local center = cam.ViewportSize / 2

    local followT = nil
    if Config.AimbotFollowTarget or Config.SilentFollowTarget then
        local ts = filterTeam(collectTargets(not isRanked()), Config.TeamCheck)
        local best, bestD
        for _, t in ipairs(ts) do
            local sp, on = cam:WorldToViewportPoint(t.aim)
            if on and sp.Z > 0 then
                local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                if d <= math.max(Config.AimbotFOV, Config.SilentFOV) then
                    if not best or d < bestD then best, bestD = t, d end
                end
            end
        end
        followT = best
    end

    if fovAimbot then
        local pos = center + Config.AimbotFOVOffset
        fovAimbot.Position = pos
        fovAimbot.Radius = Config.AimbotFOV
        fovAimbot.Color = Config.AimbotFOVColor
        fovAimbot.Visible = Config.Aimbot and Config.AimbotShowFOV
    end
    if fovSilent then
        local pos = center + Config.SilentFOVOffset
        fovSilent.Position = pos
        fovSilent.Radius = Config.SilentFOV
        fovSilent.Color = Config.SilentFOVColor
        fovSilent.Visible = Config.SilentAim and Config.SilentShowFOV
    end

    if Config.AimbotFollowTarget and followT then
        local sp, on = cam:WorldToViewportPoint(followT.aim)
        if on then
            Config.AimbotFOVOffset = Vector2.new(sp.X - center.X, sp.Y - center.Y)
            if statAimbot then
                local pn = (followT.player and followT.player.DisplayName)
                    or (followT.model and followT.model.Name) or "target"
                statAimbot.Text = "Following: " .. pn
                statAimbot.Color = Config.AimbotFOVColor
                statAimbot.Position = Vector2.new(center.X + Config.AimbotFOVOffset.X,
                    center.Y + Config.AimbotFOVOffset.Y - Config.AimbotFOV - 14)
                statAimbot.Visible = Config.Aimbot and Config.AimbotShowFOV
            end
        elseif statAimbot then
            statAimbot.Text = "No target"
            statAimbot.Color = Color3.fromRGB(200, 200, 200)
            statAimbot.Position = Vector2.new(center.X + Config.AimbotFOVOffset.X,
                center.Y + Config.AimbotFOVOffset.Y - Config.AimbotFOV - 14)
            statAimbot.Visible = Config.Aimbot and Config.AimbotShowFOV
        end
    elseif statAimbot then
        statAimbot.Visible = false
    end

    if Config.SilentFollowTarget and followT then
        local sp, on = cam:WorldToViewportPoint(followT.aim)
        if on then
            Config.SilentFOVOffset = Vector2.new(sp.X - center.X, sp.Y - center.Y)
            if statSilent then
                local pn = (followT.player and followT.player.DisplayName)
                    or (followT.model and followT.model.Name) or "target"
                statSilent.Text = "Following: " .. pn
                statSilent.Color = Config.SilentFOVColor
                statSilent.Position = Vector2.new(center.X + Config.SilentFOVOffset.X,
                    center.Y + Config.SilentFOVOffset.Y - Config.SilentFOV - 14)
                statSilent.Visible = Config.SilentAim and Config.SilentShowFOV
            end
        elseif statSilent then
            statSilent.Text = "No target"
            statSilent.Color = Color3.fromRGB(200, 200, 200)
            statSilent.Position = Vector2.new(center.X + Config.SilentFOVOffset.X,
                center.Y + Config.SilentFOVOffset.Y - Config.SilentFOV - 14)
            statSilent.Visible = Config.SilentAim and Config.SilentShowFOV
        end
    elseif statSilent then
        statSilent.Visible = false
    end
end

RunService:BindToRenderStep("SpectreESP", Enum.RenderPriority.Last.Value - 1, function()
    if not hasDrawing then return end
    pcall(espStep)
end)
RunService:BindToRenderStep("SpectreFOV", Enum.RenderPriority.Last.Value + 1, function()
    pcall(fovStep)
end)

-- SHOT HOOK + TRACERS + RECOIL
local silent_redirect, ShotLineRef
local function drawTracer(origin, endPos)
    if not origin or not endPos then return end
    local start = origin
    local cam = getCam()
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
    TweenService:Create(part, TweenInfo.new(Config.TracerDuration), { Transparency = 1 }):Play()
    Debris:AddItem(part, Config.TracerDuration + 0.1)
end

task.defer(function()
    local ok2, SL = pcall(function()
        local fp = RS:WaitForChild("FirstPerson", 5)
        if not fp then return nil end
        local sl = fp:WaitForChild("ShotLine", 5)
        return sl and require(sl)
    end)
    if not (ok2 and type(SL) == "table" and type(SL.fire) == "function") then return end
    ShotLineRef = SL
    local old
    local function wrap(...)
        local args = table.pack(...)
        local aimed = nil
        if Config.SilentAim and silent_redirect then
            local ok_s, r = pcall(silent_redirect, args)
            if ok_s then aimed = r end
        end
        local res = table.pack(old(table.unpack(args, 1, args.n)))
        if Config.BulletTracers then
            local o = typeof(args[1]) == "CFrame" and args[1].Position
                or (typeof(args[1]) == "Vector3" and args[1])
            if o then
                local ep = aimed
                if not ep then
                    local d = args[2]
                    if typeof(d) == "Vector3" then
                        ep = o + d.Unit * 500
                    elseif getCam() then
                        ep = o + getCam().CFrame.LookVector * 500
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

task.defer(function()
    local ok2, R = pcall(function()
        local fp = RS:WaitForChild("FirstPerson", 5)
        if not fp then return nil end
        local r = fp:WaitForChild("Recoil", 5)
        return r and require(r)
    end)
    if not (ok2 and R and hookfunction) then return end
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

-- DEVICE / TINT / ANTIAFK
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
LP.Idled:Connect(function()
    if Config.AntiAFK then
        VU:CaptureController()
        VU:ClickButton2(Vector2.new())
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
    local ts = filterTeam(collectTargets(not isRanked()), Config.TeamCheck)
    for _, t in ipairs(ts) do
        local sp, on = cam:WorldToViewportPoint(t.aim)
        if on and sp.Z > 0 then
            local d = (Vector2.new(sp.X, sp.Y) - ctr).Magnitude
            if d <= Config.AimbotFOV and (not Config.WallCheck or isVisible(t.model, getAimPart(t.model, Config.AimPart) or getHead(t.model))) then
                local sc = d
                if Config.AimPriority == "Distance" then sc = (cam.CFrame.Position - t.aim).Magnitude end
                local entry = { pos = t.aim, uid = t.uid, score = sc, model = t.model, player = t.player }
                if t.uid == lockedTarget then locked = entry end
                if not best or sc < bestD then bestD, best = sc, entry end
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
    local ts = filterTeam(collectTargets(not isRanked()), Config.SilentTeamCheck)
    for _, t in ipairs(ts) do
        local sp, on = cam:WorldToViewportPoint(t.aim)
        if on and sp.Z > 0 then
            local d = (Vector2.new(sp.X, sp.Y) - ctr).Magnitude
            if d <= Config.SilentFOV and (not Config.SilentWallCheck or isVisible(t.model, getAimPart(t.model, Config.AimPart) or getHead(t.model))) then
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
local AS = { busy = false, fails = {}, cooldown = 0 }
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
        local ok3 = pcall(function() b:Activate() end)
        if ok3 then return true end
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
local METHODS = { remote = m_remote, tool = m_tool, firebutton = m_fb,
    virtualuser = m_vu, vim = m_vim }
local ORDER = { "remote", "tool", "firebutton", "virtualuser", "vim" }
local function tryM(n)
    local f = METHODS[n]
    if not f then return false end
    local ok4, r = pcall(f)
    if not ok4 then return false end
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

RunService:BindToRenderStep("SpectreAim", Enum.RenderPriority.Camera.Value + 2, function(dt)
    local cam = getCam()
    if not cam then return end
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
    local ts = filterTeam(collectTargets(not isRanked()), Config.TeamCheck)
    for _, t in ipairs(ts) do
        local part
        if Config.TriggerPart == "Head" then part = getHead(t.model)
        elseif Config.TriggerPart == "Torso" then
            part = t.model and (t.model:FindFirstChild("Torso") or t.model:FindFirstChild("UpperTorso"))
        else part = t.model and getHead(t.model) end
        if part and part:IsA("BasePart") then
            local vp, on = cam:WorldToViewportPoint(part.Position)
            if on and vp.Z > 0 then
                local d = (Vector2.new(vp.X, vp.Y) - ctr).Magnitude
                if d <= Config.TriggerFOV and isVisible(t.model, part) then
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

-- VIEWMODEL: find, chams, offset (RoSiege logic)
local function findViewmodel(weaponPrefix)
    local pg = LP:FindFirstChild("PlayerGui")
    if pg then
        for _, gui in ipairs(pg:GetChildren()) do
            if gui:IsA("ScreenGui") then
                for _, d in ipairs(gui:GetDescendants()) do
                    if d:IsA("WorldModel") then
                        for _, m in ipairs(d:GetChildren()) do
                            if m:IsA("Model") and (string.find(m.Name, "Viewmodel", 1, true)
                                or string.find(m.Name, "ViewModel", 1, true)) then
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
            if d:IsA("Model") and (string.find(d.Name, "ViewModel", 1, true) or string.find(d.Name, "Viewmodel", 1, true)) then
                return d
            end
        end
    end
    return nil
end

local vmSaved = {}
local function restoreVm(model)
    local saved = vmSaved[model]
    if not saved then return end
    for part, orig in pairs(saved) do
        if part and part.Parent then
            pcall(function()
                part.Material = orig.mat
                part.Color = orig.col
            end)
        end
    end
    vmSaved[model] = nil
end

local function updateViewmodelChams()
    if not Config.VMNeon then
        for m in pairs(vmSaved) do restoreVm(m) end
        return
    end
    local vm = findViewmodel()
    if not vm then
        for m in pairs(vmSaved) do restoreVm(m) end
        return
    end
    for m in pairs(vmSaved) do
        if m ~= vm then restoreVm(m) end
    end
    local saved = vmSaved[vm]
    if not saved then saved = {}; vmSaved[vm] = saved end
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

local vmOffBase, vmOffApplied, vmOffRoot = nil, nil, nil
local currentWeapon = nil

local function findVmRoot(vm, weaponPrefix)
    if weaponPrefix then
        local named = vm:FindFirstChild(weaponPrefix .. "_Root")
        if named and named:IsA("BasePart") then return named end
    end
    for _, p in ipairs(vm:GetDescendants()) do
        if p:IsA("BasePart") and string.find(p.Name, "Root", 1, true) then return p end
    end
    return vm.PrimaryPart
end

local function applyViewmodelOffset(weaponPrefix)
    if not Config.VMOffset then
        if vmOffApplied and vmOffBase and vmOffRoot and vmOffRoot.Parent then
            pcall(function() vmOffRoot.CFrame = vmOffBase end)
        end
        vmOffBase, vmOffApplied, vmOffRoot = nil, nil, nil
        return
    end
    local vm = findViewmodel(weaponPrefix)
    if not vm then
        vmOffBase, vmOffApplied, vmOffRoot = nil, nil, nil
        return
    end
    local root = findVmRoot(vm, weaponPrefix)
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
end

RunService:BindToRenderStep("SpectreVMOff", Enum.RenderPriority.Last.Value + 2, function()
    pcall(applyViewmodelOffset, currentWeapon)
end)

-- SKINS (RoSiege logic)
local KNOWN_WEAPONS = { "M590A1", "AK12", "C9VIPER", "MP7", "R4C", "F2", "KRV12", "P57", "P12", "SHIELD", "SMG12", "M4" }
local SkinsCatalog = (function()
    local ok5, S = pcall(require, RS.Lobby:WaitForChild("WeaponSkins"))
    if ok5 and type(S) == "table" then return S end
    return {}
end)()
local skinSaved = {}

local function weaponKeyOf(name)
    for _, w in ipairs(KNOWN_WEAPONS) do
        if #name >= #w and string.sub(name, -#w) == w then return w end
    end
    return nil
end

local function detectWeapon()
    local pg = LP:FindFirstChild("PlayerGui")
    if pg then
        for _, gui in ipairs(pg:GetChildren()) do
            if gui:IsA("ScreenGui") and string.find(gui.Name, "FirstPersonView", 1, true) and gui.Enabled then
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
    local saved = skinSaved[model]
    if not saved then return end
    for part, orig in pairs(saved.parts) do
        if part and part.Parent then
            pcall(function()
                part.Color = orig.col
                if orig.sa then orig.sa:Clone().Parent = part end
            end)
        end
    end
    skinSaved[model] = nil
end

local function skinRestoreAll()
    for model in pairs(skinSaved) do skinRestore(model) end
end

local function skinFind(weapon)
    if not weapon or not Config.SkinSel then return nil end
    for _, s in pairs(SkinsCatalog) do
        if type(s) == "table" and s.Id == Config.SkinSel then
            for _, w in ipairs(s.Fits or {}) do
                if w == weapon then return s end
            end
        end
    end
    return nil
end

local DARK_HINTS = { Mag = true, Grip = true, Trigger = true, Stock = true, Bolt = true }
local GENERIC_PARTS = { Magazine = true, ChargingHandle = true }

local function skinApplyToModel(model, skin, weaponPrefix)
    local saved = skinSaved[model]
    if saved and saved.skinId == skin.Id then return end
    if saved then skinRestore(model) end
    saved = { skinId = skin.Id, parts = {} }
    skinSaved[model] = saved
    local prefixLow = weaponPrefix and string.lower(weaponPrefix) or nil
    for _, p in ipairs(model:GetDescendants()) do
        if p:IsA("BasePart") then
            local low = string.lower(p.Name)
            if string.find(low, "arm", 1, true) or string.find(low, "hand", 1, true)
                or string.find(low, "sleeve", 1, true) or string.find(low, "glove", 1, true) then
                continue
            end
            if prefixLow and not string.find(low, prefixLow, 1, true) and not GENERIC_PARTS[p.Name] then
                continue
            end
            local entry = { col = p.Color, sa = nil }
            local sa = p:FindFirstChildOfClass("SurfaceAppearance")
            if sa then
                entry.sa = sa:Clone()
                sa:Destroy()
            end
            saved.parts[p] = entry
            local useB = DARK_HINTS[p.Name] == true
            pcall(function() p.Color = useB and skin.B or skin.A end)
        end
    end
end

local function skinStep()
    for m in pairs(skinSaved) do
        if not m.Parent then skinSaved[m] = nil end
    end
    if not Config.SkinChanger or not Config.SkinSel then
        skinRestoreAll()
        return
    end
    local weapon = if Config.SkinWeaponSel == "Auto" then currentWeapon else Config.SkinWeaponSel
    local skin = skinFind(weapon)
    if not skin then
        skinRestoreAll()
        return
    end
    local vm = findViewmodel(weapon)
    if vm then
        skinApplyToModel(vm, skin, weapon)
    end
    local folder = BodyIndex.folder()
    if folder then
        for _, body in ipairs(folder:GetChildren()) do
            if body:IsA("Model") then
                local gunModel = body:FindFirstChild(weapon)
                if gunModel and gunModel:IsA("Model") then
                    skinApplyToModel(gunModel, skin)
                end
            end
        end
    end
end

local lastWeaponCheck = 0
local lastSkinStep = 0
local lastVmCham = 0
RunService.Heartbeat:Connect(function()
    local nowH = os.clock()
    if nowH - lastWeaponCheck > 0.25 then
        lastWeaponCheck = nowH
        currentWeapon = detectWeapon()
    end
    if nowH - lastVmCham > 0.3 then
        lastVmCham = nowH
        pcall(updateViewmodelChams)
    end
    if nowH - lastSkinStep > 0.4 then
        lastSkinStep = nowH
        pcall(skinStep)
    end
end)

-- LIGHTING / NO WALK / TEXTURES
local savedLighting = { done = false }
local function storeLighting()
    if savedLighting.done then return end
    savedLighting.done = true
    savedLighting.Brightness = Lighting.Brightness
    savedLighting.Ambient = Lighting.Ambient
    savedLighting.OutdoorAmbient = Lighting.OutdoorAmbient
    savedLighting.GlobalShadows = Lighting.GlobalShadows
    savedLighting.FogEnd = Lighting.FogEnd
    savedLighting.FogStart = Lighting.FogStart
    savedLighting.atmos = {}
    for _, d in ipairs(Lighting:GetChildren()) do
        if d:IsA("Atmosphere") then savedLighting.atmos[d] = d.Density end
    end
end
local function restoreLighting()
    if not savedLighting.done then return end
    if savedLighting.Brightness then Lighting.Brightness = savedLighting.Brightness end
    if savedLighting.Ambient then Lighting.Ambient = savedLighting.Ambient end
    if savedLighting.OutdoorAmbient then Lighting.OutdoorAmbient = savedLighting.OutdoorAmbient end
    if savedLighting.GlobalShadows ~= nil then Lighting.GlobalShadows = savedLighting.GlobalShadows end
    if savedLighting.FogEnd then Lighting.FogEnd = savedLighting.FogEnd end
    if savedLighting.FogStart then Lighting.FogStart = savedLighting.FogStart end
    for atmos, density in pairs(savedLighting.atmos) do
        if atmos.Parent then pcall(function() atmos.Density = density end) end
    end
    savedLighting = { done = false }
end
RunService.Heartbeat:Connect(function()
    if Config.Fullbright or Config.NoShadows or Config.NoFog then
        storeLighting()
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
    elseif savedLighting.done then
        restoreLighting()
    end
end)

RunService.RenderStepped:Connect(function()
    if not Config.NoWalkAnim then return end
    local folder = BodyIndex.folder()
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
                local entry = {}
                if d.TextureID ~= "" then entry.textureId = d.TextureID end
                if d.Material ~= Enum.Material.SmoothPlastic then entry.material = d.Material end
                if next(entry) then
                    texSaved[d] = entry
                    if entry.textureId then pcall(function() d.TextureID = "" end) end
                    if entry.material then pcall(function() d.Material = Enum.Material.SmoothPlastic end) end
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
    local lastPass = 0
    while task.wait(0.5) do
        local nowT = os.clock()
        if Config.NoTextures and nowT - lastPass > 1.5 then
            lastPass = nowT
            pcall(stripTextures)
        elseif not Config.NoTextures and next(texSaved) then
            pcall(restoreTextures)
        end
    end
end)

print("[SpectreMain] loaded. mode=" .. MODE .. " Drawing=" .. tostring(hasDrawing))