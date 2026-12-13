-- SAR v2.2 | Server Script under a uniquely named unanchored NPC rig.
-- Or put this Script in ServerScriptService with a rig named FarmBot in Workspace.
-- Place a small anchored non-colliding SARDepot part in Workspace.
-- Dedicated test place: actual drops are transferred into ServerStorage.
-- Workspace.DroppedItems: loose Tool/Model/Part drops, or tag loose drops SARResource.
-- Workspace.Characters: named zombie rigs, or tag enemy NPC models SARZombie.
-- Attributes: Farming (bool), Capacity (default 10), Category (empty = all).
-- Put trusted Tools in NPC.Equipment (Folder). Use unanchored handles.
-- Pack: IsBackpack=true or name containing Backpack. Weapon: Damage > 0
-- or BaseDamage (number attribute or numeric child), optional Cooldown in seconds.
-- The NPC applies game damage itself. Use passive Tools without extra damage scripts.
-- FarmState exposes current action. No player controls or client remotes.
local Players = game:GetService("Players")
local Pathfinding = game:GetService("PathfindingService")
local Tags = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local function setupError(reason)
    warn("[SAR FarmBot] " .. reason)
end
if not game:GetService("RunService"):IsServer() or not script or not script.Parent then
    return setupError("Run as a server Script in Roblox Studio, inside an NPC rig or ServerScriptService.")
end
local bot = script.Parent
if bot == game:GetService("ServerScriptService") then
    bot = workspace:WaitForChild("FarmBot", 10)
end
if not bot or not bot:IsA("Model") or not bot:IsDescendantOf(workspace) or Players:GetPlayerFromCharacter(bot) then
    return setupError("Expected an NPC Model in Workspace. For ServerScriptService, name it FarmBot.")
end
local human = bot:WaitForChild("Humanoid", 10)
if not human or not human:IsA("Humanoid") then
    return setupError("Missing Humanoid in " .. bot.Name)
end
local root = bot:WaitForChild("HumanoidRootPart", 10)
if not root or not root:IsA("BasePart") then
    return setupError("Missing HumanoidRootPart in " .. bot.Name)
end
local depot = workspace:WaitForChild("SARDepot", 10)
if not depot or not depot:IsA("BasePart") then
    return setupError("Add a Part named SARDepot directly under Workspace.")
end
local function folder(parent, name)
    local f = parent:FindFirstChild(name) or Instance.new("Folder")
    assert(f:IsA("Folder"))
    f.Name = name
    f.Parent = parent
    return f
end
if root.Anchored then error("Unanchor the NPC rig before running FarmBot") end
if root:CanSetNetworkOwnership() then root:SetNetworkOwner(nil) end
local stock = folder(ServerStorage, "SARStock")
local bag = folder(ServerStorage, bot.Name .. "_Cargo")
local retry = setmetatable({}, {__mode = "k"})
local function active()
    return bot:IsDescendantOf(workspace) and human.Health > 0 and bot:GetAttribute("Farming") ~= false
end

-- Exact names from SAR_Hub_v31. Fuel is excluded by default.
local groups = {
    Medical = {
        "medkit", "advanced medkit", "first aid", "bandage", "compound r",
        "compound s", "compound i", "recovery compound", "compound", "stimpack",
        "adrenaline", "radiation pill", "syringe", "painkiller", "pill",
        "antidote", "vaccine", "blood", "heal", "medical"
    },
    Batteries = {
        "battery", "battery pack", "car battery", "large battery", "super battery",
        "alien battery", "power cell", "energy cell", "gói pin", "pin", "cell"
    },
    Scraps = {
        "scrap", "scraps", "screws", "screw", "metal", "refined metal", "metal sheet",
        "wood", "plank", "log", "stone", "rock", "iron", "steel", "copper",
        "copper wire", "cloth", "fabric", "wire", "tape", "gear", "spring", "pipe",
        "bolt", "nail", "dumbell", "dumbbell", "bucket", "tray", "spatula",
        "exhaust pipe", "satellite dish", "watch", "ac", "reactor component",
        "tv", "circuit board", "motherboard", "microchip", "engine part",
        "alien material", "alien scrap", "alien core", "alien crystal", "dark matter", "uranium"
    },
    Food = {
        "bloxiade", "bloxy cola", "cola", "soda", "water", "water bottle", "juice",
        "drink", "food", "bread", "apple", "meat", "cooked meat", "raw meat",
        "steak", "burger", "pizza", "soup", "beans", "can of beans", "snack",
        "energy bar", "ration", "ration pack", "berry", "carrot", "mre", "chips"
    },
}
local categories = {}
for group, names in groups do
    for _, name in names do categories[name] = group end
end
local enemies = {
    zombie=true, ["muscle zombie"]=true, ["explosive zombie"]=true,
    ["normal zombie"]=true, crawler=true, screamer=true, ghost=true,
}
local function body(obj)
    if obj:IsA("BasePart") then return obj end
    if obj:IsA("Model") then
        return obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
    end
    if obj:IsA("Tool") then return obj:FindFirstChild("Handle") end
end
local function candidates(folderName, tag)
    local list = Tags:GetTagged(tag)
    local container = workspace:FindFirstChild(folderName)
    if container then
        for _, obj in container:GetChildren() do table.insert(list, obj) end
    end
    return list, container
end
local function ready(obj)
    return obj:IsDescendantOf(workspace) and (retry[obj] or 0) <= time()
end
local function hostile(obj)
    if obj == bot or not obj:IsA("Model") or Players:GetPlayerFromCharacter(obj) then return end
    if obj:GetAttribute("Friendly") or obj:IsDescendantOf(bot) or not ready(obj) then return end
    if not Tags:HasTag(obj, "SARZombie") and not enemies[obj.Name:lower()] then return end
    local h = obj:FindFirstChildOfClass("Humanoid")
    if h and h.Health > 0 then return h end
end
local function threat()
    local best, distance = nil, 28
    local list = candidates("Characters", "SARZombie")
    for _, obj in list do
        if hostile(obj) then
            local part = body(obj)
            if part and part:IsA("BasePart") then
                local d = (root.Position - part.Position).Magnitude
                if d < distance then best, distance = obj, d end
            end
        end
    end
    return best
end
local function wanted(obj, container)
    if not ready(obj) or obj == depot or obj == bot or obj:IsAncestorOf(bot) then return false end
    local tagged = Tags:HasTag(obj, "SARResource")
    if obj.Parent ~= container and not (tagged and obj.Parent == workspace) then return false end
    if obj:FindFirstChildWhichIsA("Humanoid", true) then return false end
    local name = obj.Name:lower()
    if name:find("fuel", 1, true) then return false end
    local group = obj:GetAttribute("Category") or categories[name]
    local filter = bot:GetAttribute("Category")
    return (tagged or group ~= nil) and group ~= "Fuel" and group ~= "Fuels" and (not filter or filter == "" or filter == group)
end
local function nearest()
    local best, distance = nil, math.huge
    local list, container = candidates("DroppedItems", "SARResource")
    for _, obj in list do
        if wanted(obj, container) then
            local part = body(obj)
            if part and part:IsA("BasePart") then
                local d = (root.Position - part.Position).Magnitude
                if d < distance then best, distance = obj, d end
            end
        end
    end
    return best
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = {bot}
local function close(obj, part)
    local delta = part.Position - root.Position
    if delta.Magnitude > 5 then return false end
    local hit = workspace:Raycast(root.Position, delta, params)
    return not hit or hit.Instance == obj or hit.Instance:IsDescendantOf(obj)
end

local function capacity()
    return math.max(1, math.floor(tonumber(bot:GetAttribute("Capacity")) or 10))
end
local function valid(obj, mode)
    if not active() or not ready(obj) then return false end
    if mode == "Fight" then return hostile(obj) ~= nil and (obj.Parent == workspace:FindFirstChild("Characters") or Tags:HasTag(obj, "SARZombie")) end
    if mode == "Return" then return obj == depot end
    return wanted(obj, workspace:FindFirstChild("DroppedItems")) and #bag:GetChildren() < capacity()
end
-- Only use gear intentionally supplied to the NPC, never untrusted world drops.
local gear = folder(bot, "Equipment")
local function stat(tool, key)
    local value = tool:GetAttribute(key)
    if value == nil then
        local child = tool:FindFirstChild(key)
        if child and (child:IsA("NumberValue") or child:IsA("IntValue")) then value = child.Value end
    end
    local n = tonumber(value)
    if n and n == n and math.abs(n) < math.huge then return n end
end
local function bestTool(mode)
    local chosen, score, delay = nil, -1, math.huge
    for _, owner in {bot, gear} do
        for _, tool in owner:GetChildren() do
            if not tool:IsA("Tool") or not tool.Enabled then continue end
            local handle = tool:FindFirstChild("Handle")
            if tool.RequiresHandle and not (handle and handle:IsA("BasePart")) then continue end
            if handle and handle:IsA("BasePart") and handle.Anchored then continue end
            local pack = tool:GetAttribute("IsBackpack") == true or tool.Name:lower():find("backpack", 1, true) ~= nil
            local power = stat(tool, "Damage") or stat(tool, "BaseDamage")
            local cooldown = math.max(0.2, stat(tool, "Cooldown") or 0.8)
            if mode == "Fight" then
                if pack or not power or power <= 0 then continue end
            else
                if not pack then continue end
                power = stat(tool, "Capacity") or 0
            end
            if power > score or (power == score and cooldown < delay) then
                chosen, score, delay = tool, power, cooldown
            end
        end
    end
    return chosen, score, delay
end
local function equip(mode)
    local current = bot:FindFirstChildOfClass("Tool")
    bot:SetAttribute("HeldTool", current and current.Name or "")
    local tool, damage, cooldown = bestTool(mode)
    if not tool then
        bot:SetAttribute("FarmState", mode == "Fight" and "NeedWeapon" or "NeedBackpack")
        return
    end
    for _, held in bot:GetChildren() do
        if held:IsA("Tool") and held ~= tool then held.Parent = gear end
    end
    if tool.Parent ~= bot then human:EquipTool(tool) end
    if tool.Parent ~= bot then
        bot:SetAttribute("FarmState", "EquipFailed")
        return
    end
    bot:SetAttribute("HeldTool", tool.Name)
    return tool, damage, cooldown
end
-- Sweep a torso-sized box along travel direction. Check ground before sidestepping.
local sensor = RaycastParams.new()
sensor.FilterType = Enum.RaycastFilterType.Exclude
sensor.RespectCanCollide = true
sensor.CollisionGroup = root.CollisionGroup
-- Publish a full 360-degree scan even while idle or standing still.
task.spawn(function()
    local radar = RaycastParams.new()
    radar.FilterType = Enum.RaycastFilterType.Exclude
    radar.FilterDescendantsInstances = {bot}
    radar.RespectCanCollide = true
    radar.CollisionGroup = root.CollisionGroup
    while root:IsDescendantOf(workspace) and human.Health > 0 do
        if active() then
            local origin = root.Position
            local nearestWall, sectors = 12, 0
            for i = 0, 11 do
                local angle = math.rad(i * 30)
                local hit = workspace:Raycast(origin, Vector3.new(math.sin(angle), 0, math.cos(angle)) * 12, radar)
                if hit then
                    sectors += 1
                    nearestWall = math.min(nearestWall, hit.Distance)
                end
            end
            bot:SetAttribute("BlockedSectors", sectors)
            bot:SetAttribute("NearestObstacle", math.round(nearestWall * 10) / 10)
        end
        task.wait(0.4)
    end
end)
local function avoid(obj, delta)
    local flat = Vector3.new(delta.X, 0, delta.Z)
    if flat.Magnitude < 1.6 or human.FloorMaterial == Enum.Material.Air then return false end
    sensor.FilterDescendantsInstances = {bot, obj}
    local origin = root.Position
    local forward = flat.Unit
    local frame = CFrame.lookAt(origin, origin + forward)
    local size = Vector3.new(2.4, 3, 0.4)
    local function wall(vector)
        return workspace:Blockcast(frame, size, vector, sensor)
    end
    if not wall(forward * math.min(4, flat.Magnitude)) then return false end
    local best, clearance = nil, -1
    for _, angle in {45, -45, 90, -90, 135, -135} do
        local vector = CFrame.Angles(0, math.rad(angle), 0):VectorToWorldSpace(forward) * 3.5
        if wall(vector) then continue end
        local goal = origin + vector
        local ground = workspace:Raycast(goal, Vector3.new(0, -6, 0), sensor)
        if not ground or ground.Normal.Y < 0.7 or ground.Material == Enum.Material.Water then continue end
        local ahead = workspace:Blockcast(frame + vector, size, forward * 5, sensor)
        local score = (ahead and ahead.Distance or 5) + forward:Dot(vector.Unit)
        if score > clearance then best, clearance = goal, score end
    end
    if not best then return false end
    bot:SetAttribute("FarmState", "Avoid")
    human:MoveTo(best)
    local deadline = time() + 0.65
    repeat
        task.wait(0.08)
    until not active() or time() >= deadline or (best - root.Position).Magnitude < 1.2
    return true
end
local detours = setmetatable({}, {__mode = "k"})
local function navigate(obj, mode, part, tool)
    local destination = part.Position
    local path = Pathfinding:CreatePath({AgentCanJump=true, WaypointSpacing=4})
    local ok = pcall(function() path:ComputeAsync(root.Position, destination) end)
    if not ok or path.Status ~= Enum.PathStatus.Success then
        path:Destroy()
        retry[obj] = time() + (mode == "Loot" and 8 or 1)
        return
    end
    local points = path:GetWaypoints()
    local index, blocked = 2, false
    local connection = path.Blocked:Connect(function(i)
        if i >= index then blocked = true end
    end)
    local scan, probe = time(), time()
    local previous = detours[obj]
    if previous and (previous.origin - root.Position).Magnitude > 8 then detours[obj] = nil end
    while index <= #points and not blocked and valid(obj, mode) do
        local point = points[index]
        if point.Action == Enum.PathWaypointAction.Jump then human.Jump = true end
        human:MoveTo(point.Position)
        local limit = time() + 2.5
        while true do
            task.wait(0.1)
            if blocked or (tool and tool.Parent ~= bot) or not valid(obj, mode) or body(obj) ~= part
                or close(obj, part) or (destination - part.Position).Magnitude > 4 then
                blocked = true
                break
            end
            if time() >= scan then
                scan = time() + 0.35
                local danger = threat()
                if danger and danger ~= obj then blocked = true break end
            end
            local delta = root.Position - point.Position
            if Vector3.new(delta.X, 0, delta.Z).Magnitude < 1.6 and math.abs(delta.Y) < 5 then break end
            if time() >= probe and point.Action ~= Enum.PathWaypointAction.Jump then
                probe = time() + 0.2
                local history = detours[obj] or {origin=root.Position, count=0}
                if history.count < 2 and avoid(obj, delta) then
                    history.count += 1
                    detours[obj] = history
                    blocked = true
                    break
                end
            end
            if time() >= limit then
                detours[obj] = nil
                retry[obj] = time() + 1
                blocked = true
                break
            end
        end
        index += 1
    end
    connection:Disconnect()
    path:Destroy()
    if root.Parent then human:MoveTo(root.Position) end
    if not blocked and valid(obj, mode) and not close(obj, part) then retry[obj] = time() + 2 end
end

local nextHit = 0
local function step()
    if not active() then bot:SetAttribute("FarmState", "Paused") return end
    local obj, mode = threat(), "Fight"
    if not obj then
        local count = #bag:GetChildren()
        if count < capacity() then obj, mode = nearest(), "Loot" end
        if not obj and count > 0 then obj, mode = depot, "Return" end
    end
    if not obj or not valid(obj, mode) then
        bot:SetAttribute("FarmState", "Idle")
        return
    end
    local tool, damage, cooldown
    if mode ~= "Return" then
        tool, damage, cooldown = equip(mode)
        if not tool or not valid(obj, mode) then return end
    end
    bot:SetAttribute("FarmState", mode)
    local part = body(obj)
    if not part or not part:IsA("BasePart") then return end
    if not close(obj, part) then
        navigate(obj, mode, part, tool)
    elseif mode == "Fight" then
        local enemy = hostile(obj)
        if enemy and tool.Parent == bot and time() >= nextHit then
            nextHit = time() + cooldown
            enemy:TakeDamage(damage)
        end
    elseif mode == "Return" then
        for _, item in bag:GetChildren() do item.Parent = stock end
    elseif tool.Parent == bot and not threat() then
        obj.Parent = bag
    end
end
while bot:IsDescendantOf(workspace) and human.Health > 0 do
    step()
    task.wait(0.2)
end
