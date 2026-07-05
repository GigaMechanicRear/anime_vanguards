--[[
    Anime Vanguards Hub | Rayfield UI
    Auto Place Units / Auto Wave Clear / Unit ESP / Infinite Gold (visual) / Speed
]]

local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer

local Window = Rayfield:CreateWindow({
    Name = "Anime Vanguards Hub",
    LoadingTitle = "NightmareHub",
    LoadingSubtitle = "Enjoy!",
    Theme = "Default",
    ConfigurationSaving = { Enabled = false }
})

local State = {
    AutoPlace = false,
    PlaceDelay = 2.0,
    SelectedUnit = 1, -- hotbar slot
    AutoWave = false,
    UnitESP = false,
    InfGold = false,
    SpeedEnabled = false,
    WalkSpeed = 16,
}

-- ================= Remote discovery =================
local function findRemotes(keywords)
    local found = {}
    pcall(function()
        for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
            if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
                local n = obj.Name:lower()
                for _, kw in ipairs(keywords) do
                    if n:find(kw) then
                        table.insert(found, obj)
                        break
                    end
                end
            end
        end
    end)
    return found
end

local placeRemotes = findRemotes({"place", "spawn", "summon"})
local waveRemotes = findRemotes({"vote", "skip", "start", "wave"})

local function fireRemote(remote, ...)
    local ok = pcall(function(...)
        if remote:IsA("RemoteEvent") then
            remote:FireServer(...)
        else
            remote:InvokeServer(...)
        end
    end, ...)
    return ok
end

-- ================= Placement position (next to the enemy track) =================
local function getTrackPosition()
    -- tower defense maps keep the path in a folder like "Path"/"Track"/"Waypoints"
    for _, name in ipairs({"Path", "Paths", "Track", "Waypoints", "Nodes"}) do
        local folder = workspace:FindFirstChild(name) or (workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild(name))
        if folder then
            local parts = {}
            for _, p in ipairs(folder:GetDescendants()) do
                if p:IsA("BasePart") then table.insert(parts, p) end
            end
            if #parts > 0 then
                local mid = parts[math.ceil(#parts / 2)]
                -- offset sideways from the track so the unit is placeable
                return mid.Position + mid.CFrame.RightVector * (6 + math.random() * 4)
            end
        end
    end
    -- fallback: near own character
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if hrp then
        return hrp.Position + Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))
    end
    return nil
end

-- ================= Auto Place Units =================
task.spawn(function()
    while true do
        if State.AutoPlace and #placeRemotes > 0 then
            local pos = getTrackPosition()
            if pos then
                for _, remote in ipairs(placeRemotes) do
                    -- common arg shapes across TD games; try the usual ones
                    if fireRemote(remote, State.SelectedUnit, CFrame.new(pos)) then break end
                    if fireRemote(remote, tostring(State.SelectedUnit), pos) then break end
                    if fireRemote(remote, { Unit = State.SelectedUnit, Position = pos }) then break end
                end
            end
            task.wait(State.PlaceDelay)
        else
            task.wait(0.5)
        end
    end
end)

-- ================= Auto Wave Clear (start / skip votes) =================
task.spawn(function()
    while true do
        if State.AutoWave and #waveRemotes > 0 then
            for _, remote in ipairs(waveRemotes) do
                fireRemote(remote, true) -- vote yes
                fireRemote(remote)
            end
        end
        task.wait(3)
    end
end)

-- ================= Unit ESP =================
local espFolder = Instance.new("Folder")
espFolder.Name = "AVUnitESP"
espFolder.Parent = game:GetService("CoreGui")

local unitBillboards = {}

local function findUnitsFolder()
    for _, name in ipairs({"Units", "Towers", "PlacedUnits"}) do
        local f = workspace:FindFirstChild(name)
        if f then return f end
    end
    return nil
end

RunService.Heartbeat:Connect(function()
    if not State.UnitESP then
        for model, bb in pairs(unitBillboards) do
            bb:Destroy()
            unitBillboards[model] = nil
        end
        return
    end
    local unitsFolder = findUnitsFolder()
    if not unitsFolder then return end

    for _, unit in ipairs(unitsFolder:GetChildren()) do
        if unit:IsA("Model") then
            local part = unit.PrimaryPart or unit:FindFirstChildWhichIsA("BasePart")
            if part then
                if not unitBillboards[unit] then
                    local bb = Instance.new("BillboardGui")
                    bb.Size = UDim2.new(0, 140, 0, 32)
                    bb.StudsOffset = Vector3.new(0, 4, 0)
                    bb.AlwaysOnTop = true
                    bb.Parent = espFolder
                    local label = Instance.new("TextLabel")
                    label.Name = "Info"
                    label.Size = UDim2.new(1, 0, 1, 0)
                    label.BackgroundTransparency = 1
                    label.TextColor3 = Color3.fromRGB(90, 200, 255)
                    label.TextStrokeTransparency = 0
                    label.TextScaled = true
                    label.Parent = bb
                    unitBillboards[unit] = bb
                end
                local bb = unitBillboards[unit]
                bb.Adornee = part
                local lvl = unit:FindFirstChild("Level") or unit:FindFirstChild("Upgrade")
                bb.Info.Text = string.format("%s%s", unit.Name,
                    (lvl and (lvl:IsA("IntValue") or lvl:IsA("NumberValue"))) and (" [Lv." .. lvl.Value .. "]") or "")
            end
        end
    end
    -- cleanup destroyed units
    for model, bb in pairs(unitBillboards) do
        if not model.Parent then
            bb:Destroy()
            unitBillboards[model] = nil
        end
    end
end)

-- ================= Infinite Gold (client-side visual patch) =================
-- NOTE: currency is server-authoritative; this only changes what YOUR client
-- displays by patching local Value objects (yen/gold/cash).
task.spawn(function()
    while task.wait(1) do
        if State.InfGold then
            pcall(function()
                local containers = { LocalPlayer, LocalPlayer:FindFirstChild("leaderstats"), ReplicatedStorage }
                for _, container in ipairs(containers) do
                    if container then
                        for _, v in ipairs(container:GetDescendants()) do
                            if v:IsA("IntValue") or v:IsA("NumberValue") then
                                local n = v.Name:lower()
                                if n:find("gold") or n:find("yen") or n:find("cash") or n:find("money") then
                                    v.Value = 99999999
                                end
                            end
                        end
                    end
                end
            end)
        end
    end
end)

-- ================= Speed =================
RunService.Heartbeat:Connect(function()
    if State.SpeedEnabled then
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if hum and hum.WalkSpeed ~= State.WalkSpeed then
            hum.WalkSpeed = State.WalkSpeed
        end
    end
end)

-- ================= UI =================
local FarmTab = Window:CreateTab("Farm", 4483362458)

FarmTab:CreateToggle({
    Name = "Auto Place Units" .. (#placeRemotes == 0 and " (remote not found)" or ""),
    CurrentValue = false,
    Callback = function(Value)
        if #placeRemotes == 0 then
            placeRemotes = findRemotes({"place", "spawn", "summon"}) -- retry after load
        end
        State.AutoPlace = Value
    end
})

FarmTab:CreateDropdown({
    Name = "Unit Slot",
    Options = {"1", "2", "3", "4", "5", "6"},
    CurrentOption = {"1"},
    Callback = function(Option)
        State.SelectedUnit = tonumber(Option[1]) or 1
    end
})

FarmTab:CreateSlider({
    Name = "Place Delay (s)",
    Range = {0.5, 10},
    Increment = 0.5,
    CurrentValue = 2,
    Callback = function(Value) State.PlaceDelay = Value end
})

FarmTab:CreateToggle({
    Name = "Auto Wave Clear (auto start/skip)",
    CurrentValue = false,
    Callback = function(Value)
        if #waveRemotes == 0 then
            waveRemotes = findRemotes({"vote", "skip", "start", "wave"})
        end
        State.AutoWave = Value
    end
})

local VisualTab = Window:CreateTab("Visuals", 4483362458)

VisualTab:CreateToggle({
    Name = "Unit ESP (name + level)",
    CurrentValue = false,
    Callback = function(Value) State.UnitESP = Value end
})

local MiscTab = Window:CreateTab("Misc", 4483362458)

MiscTab:CreateToggle({
    Name = "Infinite Gold (visual only)",
    CurrentValue = false,
    Callback = function(Value) State.InfGold = Value end
})

MiscTab:CreateToggle({
    Name = "Speed Hack",
    CurrentValue = false,
    Callback = function(Value)
        State.SpeedEnabled = Value
        if not Value then
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if hum then hum.WalkSpeed = 16 end
        end
    end
})

MiscTab:CreateSlider({
    Name = "Walk Speed",
    Range = {16, 100},
    Increment = 1,
    CurrentValue = 16,
    Callback = function(Value) State.WalkSpeed = Value end
})

-- Anti AFK
LocalPlayer.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end)

Rayfield:Notify({Title = "Anime Vanguards Hub", Content = "Loaded successfully!", Duration = 4})
