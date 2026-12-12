-- SAR | Server Script inside a uniquely named dedicated NPC rig with Humanoid and HumanoidRootPart.
-- In Workspace tag small anchored, non-colliding BaseParts SARResource. Each is one item.
-- Add a small anchored, non-colliding BasePart named SARDepot to Workspace. ServerStorage/SARStock holds collected parts.
-- NPC attributes: Farming (boolean, defaults true), Capacity (number, defaults 10),
-- Category (string, empty accepts all). Set Category on resources to filter them.
local Pathfinding = game:GetService("PathfindingService")
local Tags = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local bot = script.Parent
local human = bot:WaitForChild("Humanoid")
local root = bot:WaitForChild("HumanoidRootPart")
local depot = workspace:WaitForChild("SARDepot")
assert(depot:IsA("BasePart"), "SARDepot must be a BasePart")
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
local function wanted(item)
    local category = bot:GetAttribute("Category")
    return item:IsA("BasePart") and item.Anchored and item ~= depot
        and item:IsDescendantOf(workspace) and Tags:HasTag(item, "SARResource")
        and (not category or category == "" or item:GetAttribute("Category") == category)
end
local function nearest()
    local best, distance = nil, math.huge
    for _, item in Tags:GetTagged("SARResource") do
        if wanted(item) and (retry[item] or 0) <= time() then
            local d = (root.Position - item.Position).Magnitude
            if d < distance then
                best, distance = item, d
            end
        end
    end
    return best
end
local function valid(target)
    return active() and ((target == depot and depot:IsDescendantOf(workspace)) or wanted(target))
end
local function arrived(target)
    if (root.Position - target.Position).Magnitude > 5 then return false end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {bot}
    local hit = workspace:Raycast(root.Position, target.Position - root.Position, params)
    return not hit or hit.Instance == target
end
local function walk(target)
    if arrived(target) then return true end
    local path = Pathfinding:CreatePath()
    local ok = pcall(function()
        path:ComputeAsync(root.Position, target.Position)
    end)
    if not ok or path.Status ~= Enum.PathStatus.Success then
        path:Destroy()
        return false
    end
    local points = path:GetWaypoints()
    path:Destroy()
    for i = 2, #points do
        if not valid(target) then return false end
        local point = points[i]
        if point.Action == Enum.PathWaypointAction.Jump then human.Jump = true end
        human:MoveTo(point.Position)
        local deadline = time() + 3
        repeat
            task.wait(0.1)
            if not valid(target) or time() > deadline then return false end
            if arrived(target) then return true end
            local delta = root.Position - point.Position
        until Vector3.new(delta.X, 0, delta.Z).Magnitude < 1.6 and math.abs(delta.Y) < 5
    end
    return valid(target) and arrived(target)
end
local function capacity()
    return math.max(1, math.floor(tonumber(bot:GetAttribute("Capacity")) or 10))
end
while bot:IsDescendantOf(workspace) and human.Health > 0 do
    task.wait(0.25)
    if not active() then continue end
    local count = #bag:GetChildren()
    local target: BasePart? = nil
    if count < capacity() then target = nearest() end
    if not target and count > 0 then target = depot end
    if not target then continue end
    local reached = walk(target)
    human:MoveTo(root.Position)
    if reached and valid(target) and arrived(target) then
        if target == depot then
            for _, item in bag:GetChildren() do
                item.Parent = stock
            end
        elseif #bag:GetChildren() < capacity() then
            target.Parent = bag
        end
    elseif target == depot then
        task.wait(2)
    else
        retry[target] = time() + 10
    end
end
