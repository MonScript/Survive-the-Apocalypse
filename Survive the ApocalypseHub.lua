-- ============================================================================
-- SAR_Hub_v17.lua - Galaxy Dark UI + Auto Loot (Wiki Categories + Backpack Lock + 10x Cap + Zone)
--                     + Kill Aura + Auto Click + Continuous Light Chams ESP + Fixed Speed + Misc
-- Game: Survive the Apocalypse
-- ============================================================================

if typeof(getgenv().SAR_Hub_Cleanup) == "function" then
    pcall(getgenv().SAR_Hub_Cleanup)
end

local Running = true
local Connections = {}

-- // SERVICES //
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

local CONFIG_FILE = "SAR_Hub_User_" .. tostring(LocalPlayer.UserId) .. ".json"
local canSaveFiles = (typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function")

-- // MẶC ĐỊNH CHO NGƯỜI MỚI CHẠY: TẤT CẢ CHỨC NĂNG ĐỀU TẮT (OFF) //
local DEFAULT_CONFIG = {
    AutoSave = true,

    -- Mục 1: Auto Loot
    LootEnabled = false,        -- Công tắc chính: Loot Item (On/Off)
    LootAll = false,            -- Nhặt tất cả item (bổ sung đầy đủ theo Wiki + AC/Battery Pack/Good&Great Backpack/Blueprint)
    LootByCategory = false,     -- Chỉ nhặt item trong mục đã bật
    NoBackpackMode = false,     -- Mode ở dưới cùng Auto Loot: nhặt không cần Backpack (chỉ áp dụng khi bật LootAll)
    PickupRadius = 28,
    PickupDelay = 0.18,
    UsePickUpRemote = true,
    UseBackpackRemote = true,
    UseTouch = true,
    UsePrompt = true,
    LootCategories = {
        Food = false,           -- Đồ ăn (toàn bộ mục Food)
        Weapons = false,        -- Vũ khí (toàn bộ mục Gun tính chung cả Melee)
        Medical = false,        -- Máu (toàn bộ mục Medkit tính luôn cả Compounds)
        Fuels = false,          -- Xăng (toàn bộ mục Fuels - yêu cầu cầm Backpack trừ khi NoBackpackMode + LootAll)
        Scraps = false,         -- Phế liệu (toàn bộ mục Scraps - yêu cầu cầm Backpack trừ khi NoBackpackMode + LootAll)
        Batteries = false,      -- Pin (toàn bộ mục Batteries - yêu cầu cầm Backpack trừ khi NoBackpackMode + LootAll)
        Blueprints = false,     -- Bản vẽ (toàn bộ * Blueprint)
        Other = false,          -- Khác (Ammo, Armor, Backpack, Tools, v.v.)
    },
    Zones = {},                 -- Danh sách Zone: { { id = 1, name = "Zone 1", minX = ..., maxX = ..., minZ = ..., maxZ = ... } }

    -- Mục 2: Kill Aura + Auto Click
    KillAura = false,
    AutoClick = false,          -- Auto click không chiếm chuột khi Kill Aura đang gây sát thương & cầm vũ khí
    TargetPriority = "Nearest", -- "Nearest" | "LowestHP"
    AutoEquip = false,
    WeaponName = "",
    ExtendedRange = true,
    BaseRange = 24,
    SwingDelay = 0.12,
    MaxHitTargets = 24,
    BatchSize = 12,
    BatchInterval = 0.04,

    -- Mục 3: ESP (Chỉ 2 loại cấu hình: Charm màu nhạt xuyên tường + Phạm vi quét ESP)
    ESPEnabled = false,
    ESPMaxDistance = 450,

    -- Mục 4: Player Movement
    SpeedHack = false,
    WalkSpeed = 32,
    InfJump = false,
    NoClip = false,
    Fly = false,
    FlySpeed = 50,
    AutoSprint = false,
    BunnyHop = false,

    -- Mục 5: Misc
    AntiAFK = false,
    Fullbright = false,
    RemoveFog = false,
    SeeZone = false,
    MenuToggleKey = Enum.KeyCode.RightShift,
}

local function deepCopy(tbl)
    local out = {}
    for k, v in pairs(tbl) do
        out[k] = (type(v) == "table") and deepCopy(v) or v
    end
    return out
end

getgenv().SARConfig = deepCopy(DEFAULT_CONFIG)
local cfg = getgenv().SARConfig

-- // BỘ ĐẾM GIỚI HẠN 10 LẦN/VẬT PHẨM CHO ARMOR & GOOD/GREAT BACKPACK //
local LimitedPickupCount = {}
local MAX_LIMITED_PICKUPS = 10

local function isLimitedEquipItem(nameLower)
    if string.find(nameLower, "good backpack", 1, true) or string.find(nameLower, "great backpack", 1, true) then
        return true
    end
    if string.find(nameLower, "armor", 1, true) or string.find(nameLower, "helmet", 1, true) or string.find(nameLower, "vest", 1, true) or string.find(nameLower, "kevlar", 1, true) then
        return true
    end
    return false
end

local function isLimitedItemExhausted(nameLower)
    if not isLimitedEquipItem(nameLower) then
        return false
    end
    return (LimitedPickupCount[nameLower] or 0) >= MAX_LIMITED_PICKUPS
end

local function recordLimitedItemPickup(nameLower)
    if isLimitedEquipItem(nameLower) then
        LimitedPickupCount[nameLower] = (LimitedPickupCount[nameLower] or 0) + 1
    end
end

-- // HỆ THỐNG LƯU / TẢI SETTINGS THEO USERPLAYER //
local savePending = false

local function serializeConfig()
    local data = {}
    for k, v in pairs(cfg) do
        if typeof(v) == "EnumItem" then
            data[k] = { __enum = tostring(v.EnumType), name = v.Name }
        elseif type(v) == "table" then
            data[k] = deepCopy(v)
        elseif type(v) == "boolean" or type(v) == "number" or type(v) == "string" then
            data[k] = v
        end
    end
    return data
end

local function saveConfigNow()
    if not canSaveFiles then return false, "Executor không hỗ trợ writefile" end
    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(serializeConfig())
    end)
    if not ok or not encoded then
        return false, "Lỗi mã hóa JSON"
    end
    local okWrite, err = pcall(writefile, CONFIG_FILE, encoded)
    if not okWrite then
        return false, tostring(err)
    end
    return true, "Đã lưu " .. CONFIG_FILE
end

local function requestAutoSave()
    if not cfg.AutoSave or not canSaveFiles or savePending then return end
    savePending = true
    task.delay(0.35, function()
        savePending = false
        if Running and cfg.AutoSave then
            pcall(saveConfigNow)
        end
    end)
end

local function loadConfigFromFile()
    if not canSaveFiles or not isfile(CONFIG_FILE) then return false end
    local okRead, raw = pcall(readfile, CONFIG_FILE)
    if not okRead or type(raw) ~= "string" or raw == "" then return false end

    local okDec, decoded = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not okDec or type(decoded) ~= "table" then return false end

    for k, v in pairs(decoded) do
        if DEFAULT_CONFIG[k] ~= nil then
            if type(v) == "table" and v.__enum == "KeyCode" and type(v.name) == "string" then
                local kc = Enum.KeyCode[v.name]
                if kc then cfg[k] = kc end
            elseif type(v) == "table" and type(cfg[k]) == "table" then
                if k == "Zones" then
                    cfg.Zones = deepCopy(v)
                else
                    for subK, subV in pairs(v) do
                        cfg[k][subK] = subV
                    end
                end
            elseif type(v) == type(DEFAULT_CONFIG[k]) then
                cfg[k] = v
            end
        end
    end
    return true
end

local loadedSavedConfig = loadConfigFromFile()

-- // DANH SÁCH PHÍM BIND MENU //
local BINDABLE_KEYS = {
    { key = Enum.KeyCode.RightShift, label = "RightShift" },
    { key = Enum.KeyCode.LeftShift,  label = "LeftShift" },
    { key = Enum.KeyCode.Insert,     label = "Insert" },
    { key = Enum.KeyCode.Home,       label = "Home" },
    { key = Enum.KeyCode.End,        label = "End" },
    { key = Enum.KeyCode.F4,         label = "F4" },
    { key = Enum.KeyCode.F6,         label = "F6" },
    { key = Enum.KeyCode.F8,         label = "F8" },
    { key = Enum.KeyCode.RightAlt,   label = "RightAlt" },
}

local currentBindIndex = 1
for idx, item in ipairs(BINDABLE_KEYS) do
    if item.key == cfg.MenuToggleKey then
        currentBindIndex = idx
        break
    end
end

local function getToggleKeyLabel()
    if typeof(cfg.MenuToggleKey) == "EnumItem" then
        return cfg.MenuToggleKey.Name
    end
    return "RightShift"
end

-- // PHÂN LOẠI ITEM DỰA THEO WIKI (survive the apocalypse) //
local CATEGORY_COLORS = {
    Food       = Color3.fromRGB(165, 245, 130), -- Xanh cốm nhạt
    Weapons    = Color3.fromRGB(255, 135, 135), -- Đỏ/hồng nhạt (Gun + Melee)
    Medical    = Color3.fromRGB(125, 245, 175), -- Xanh ngọc nhạt (Medkit + Compounds)
    Fuels      = Color3.fromRGB(255, 230, 120), -- Vàng nhạt (Fuels)
    Scraps     = Color3.fromRGB(130, 225, 255), -- Xanh lam nhạt (Scraps)
    Batteries  = Color3.fromRGB(175, 245, 210), -- Mint nhạt (Batteries / Battery Pack)
    Blueprints = Color3.fromRGB(215, 155, 255), -- Tím nhạt (* Blueprint)
    Other      = Color3.fromRGB(210, 220, 245), -- Trắng xanh nhạt (Ammo, Armor, Backpack, Tools...)
}

local CATEGORY_KEYWORDS = {
    Blueprints = {
        "blueprint"
    },
    Batteries = {
        "battery", "battery pack", "gói pin", "pin", "cell"
    },
    Fuels = {
        "fuel", "refined fuel", "gasoline", "gas", "petrol", "diesel", "jerrycan",
        "kerosene", "propane", "butane", "ethanol", "biofuel", "jetfuel", "jet fuel"
    },
    Scraps = {
        "scrap", "scraps", "screws", "screw", "metal", "wood", "plank", "log",
        "stone", "rock", "iron", "steel", "copper", "cloth", "fabric", "wire",
        "tape", "gear", "bolt", "nail", "dumbell", "dumbbell", "bucket", "tray",
        "exhaust pipe", "satellite dish", "watch", "ac", "reactor component", "tv"
    },
    Medical = {
        "medkit", "bandage", "compound r", "compound s", "compound i", "compound",
        "first aid", "aid", "syringe", "painkiller", "pill", "antidote", "vaccine",
        "adrenaline", "blood", "heal", "medical"
    },
    Food = {
        "bloxiade", "bloxy cola", "cola", "soda", "water", "juice", "drink", "food",
        "bread", "apple", "meat", "steak", "burger", "pizza", "can", "canned",
        "soup", "beans", "snack", "ration", "berry", "carrot", "mre", "chips"
    },
    Weapons = {
        -- Gun
        "ak", "ar", "m4", "scar", "mp5", "uzi", "mac", "p90", "aa-12", "shotgun",
        "sniper", "awp", "barrett", "hunting rifle", "rifle", "pistol", "deagle",
        "glock", "revolver", "smg", "lmg", "gun", "crossbow", "rpg", "launcher",
        -- Melee
        "scythe", "bat", "spiked bat", "crowbar", "knife", "machete", "katana",
        "sword", "axe", "hatchet", "fire axe", "hammer", "pipe", "shovel", "dagger",
        "spear", "melee", "pan", "club", "wrench"
    },
    Other = {}
}

local function matchCategoryName(lowerName, cat)
    local list = CATEGORY_KEYWORDS[cat]
    if not list then return false end
    for _, kw in ipairs(list) do
        if string.find(lowerName, kw, 1, true) then
            return true
        end
    end
    return false
end

local function classifyItemCategory(itemObj)
    if not itemObj then return "Other", CATEGORY_COLORS.Other end
    local lowerName = string.lower(tostring(itemObj.Name or ""))

    -- Bản vẽ luôn ưu tiên xếp vào Blueprints
    if matchCategoryName(lowerName, "Blueprints") then
        return "Blueprints", CATEGORY_COLORS.Blueprints
    end
    -- Pin / Battery Pack
    if matchCategoryName(lowerName, "Batteries") then
        return "Batteries", CATEGORY_COLORS.Batteries
    end
    -- Xăng / Fuels
    if matchCategoryName(lowerName, "Fuels") then
        return "Fuels", CATEGORY_COLORS.Fuels
    end
    -- Phế liệu / Scraps
    if matchCategoryName(lowerName, "Scraps") then
        return "Scraps", CATEGORY_COLORS.Scraps
    end
    -- Máu / Medkit + Compounds
    if matchCategoryName(lowerName, "Medical") then
        return "Medical", CATEGORY_COLORS.Medical
    end
    -- Đồ ăn / Food
    if matchCategoryName(lowerName, "Food") then
        return "Food", CATEGORY_COLORS.Food
    end
    -- Vũ khí / Gun + Melee
    if matchCategoryName(lowerName, "Weapons") then
        return "Weapons", CATEGORY_COLORS.Weapons
    end

    -- Kiểm tra Attribute nếu có
    local attrType = string.lower(tostring(itemObj:GetAttribute("ItemType") or itemObj:GetAttribute("ToolType") or itemObj:GetAttribute("Category") or ""))
    if attrType ~= "" then
        if string.find(attrType, "blueprint", 1, true) then return "Blueprints", CATEGORY_COLORS.Blueprints end
        if string.find(attrType, "battery", 1, true) then return "Batteries", CATEGORY_COLORS.Batteries end
        if string.find(attrType, "fuel", 1, true) then return "Fuels", CATEGORY_COLORS.Fuels end
        if string.find(attrType, "scrap", 1, true) or string.find(attrType, "resource", 1, true) then return "Scraps", CATEGORY_COLORS.Scraps end
        if string.find(attrType, "medical", 1, true) or string.find(attrType, "compound", 1, true) then return "Medical", CATEGORY_COLORS.Medical end
        if string.find(attrType, "food", 1, true) then return "Food", CATEGORY_COLORS.Food end
        if string.find(attrType, "gun", 1, true) or string.find(attrType, "melee", 1, true) or string.find(attrType, "weapon", 1, true) then
            return "Weapons", CATEGORY_COLORS.Weapons
        end
    end

    -- Còn lại (Ammo, Armor, Good/Great Backpack, Tools, v.v.) vào mục Khác (Other)
    return "Other", CATEGORY_COLORS.Other
end

-- // HỖ TRỢ NHÂN VẬT & BALO //
local function getCharacter()
    local char = LocalPlayer.Character
    if not char then return nil, nil, nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    return char, hrp, hum
end

local function isHoldingBackpack()
    local char = LocalPlayer.Character
    if not char then return false end
    for _, obj in ipairs(char:GetChildren()) do
        if obj:IsA("Tool") or obj:IsA("Model") then
            local lower = string.lower(obj.Name)
            if string.find(lower, "backpack", 1, true) or string.find(lower, "bag", 1, true) then
                return true
            end
            local tType = string.lower(tostring(obj:GetAttribute("ToolType") or ""))
            if string.find(tType, "backpack", 1, true) or string.find(tType, "bag", 1, true) then
                return true
            end
        end
    end
    return false
end

-- // ZONE (VÙNG CẤM AUTO LOOT) //
local activeDraftZoneStart = nil -- Vector3 điểm A khi đang kéo zone
local ZoneVisualsFolder = Instance.new("Folder")
ZoneVisualsFolder.Name = "SAR_ZoneVisuals"
ZoneVisualsFolder.Parent = workspace

local DraftZonePart = nil
local SavedZoneParts = {}

local function clearZoneVisualParts()
    if DraftZonePart and DraftZonePart.Parent then
        pcall(function() DraftZonePart:Destroy() end)
    end
    DraftZonePart = nil
    for _, p in ipairs(SavedZoneParts) do
        if p and p.Parent then
            pcall(function() p:Destroy() end)
        end
    end
    table.clear(SavedZoneParts)
end

local function makeZoneGreenPart(name)
    local p = Instance.new("Part")
    p.Name = name or "SAR_ZoneBox"
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.Material = Enum.Material.ForceField
    p.Color = Color3.fromRGB(70, 255, 130)
    p.Transparency = 0.55
    p.Parent = ZoneVisualsFolder

    local sel = Instance.new("SelectionBox")
    sel.Color3 = Color3.fromRGB(90, 255, 150)
    sel.LineThickness = 0.05
    sel.SurfaceTransparency = 0.75
    sel.SurfaceColor3 = Color3.fromRGB(70, 255, 130)
    sel.Adornee = p
    sel.Parent = p

    return p
end

local function updateZoneVisuals()
    if not Running or not cfg.SeeZone then
        clearZoneVisualParts()
        return
    end

    -- Đồng bộ các Zone đã lưu
    while #SavedZoneParts > #cfg.Zones do
        local oldP = table.remove(SavedZoneParts)
        if oldP and oldP.Parent then pcall(function() oldP:Destroy() end) end
    end
    for i, z in ipairs(cfg.Zones) do
        local p = SavedZoneParts[i]
        if not p or not p.Parent then
            p = makeZoneGreenPart("SAR_SavedZone_" .. tostring(i))
            SavedZoneParts[i] = p
        end
        local sizeX = math.max(2, math.abs((z.maxX or 0) - (z.minX or 0)))
        local sizeZ = math.max(2, math.abs((z.maxZ or 0) - (z.minZ or 0)))
        local centerX = ((z.minX or 0) + (z.maxX or 0)) * 0.5
        local centerZ = ((z.minZ or 0) + (z.maxZ or 0)) * 0.5
        local centerY = (z.baseY or 0) + 2.5
        p.Size = Vector3.new(sizeX, 5, sizeZ)
        p.CFrame = CFrame.new(centerX, centerY, centerZ)
    end

    -- Hiển thị vùng đang kéo dở từ điểm A đến vị trí hiện tại
    local _, hrp = getCharacter()
    if activeDraftZoneStart and hrp then
        if not DraftZonePart or not DraftZonePart.Parent then
            DraftZonePart = makeZoneGreenPart("SAR_DraftZone")
        end
        local minX = math.min(activeDraftZoneStart.X, hrp.Position.X)
        local maxX = math.max(activeDraftZoneStart.X, hrp.Position.X)
        local minZ = math.min(activeDraftZoneStart.Z, hrp.Position.Z)
        local maxZ = math.max(activeDraftZoneStart.Z, hrp.Position.Z)
        local sizeX = math.max(2, maxX - minX)
        local sizeZ = math.max(2, maxZ - minZ)
        DraftZonePart.Size = Vector3.new(sizeX, 5.5, sizeZ)
        DraftZonePart.CFrame = CFrame.new((minX + maxX) * 0.5, hrp.Position.Y + 2.5, (minZ + maxZ) * 0.5)
    elseif DraftZonePart and DraftZonePart.Parent then
        pcall(function() DraftZonePart:Destroy() end)
        DraftZonePart = nil
    end
end

local function isPositionInAnyZone(pos)
    if not pos or type(cfg.Zones) ~= "table" or #cfg.Zones == 0 then
        return false
    end
    for _, z in ipairs(cfg.Zones) do
        if pos.X >= z.minX and pos.X <= z.maxX and pos.Z >= z.minZ and pos.Z <= z.maxZ then
            return true
        end
    end
    return false
end

-- // LƯU TRẠNG THÁI GỐC CỦA LIGHTING //
local OriginalLighting = {
    Captured = false,
    Ambient = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient,
    Brightness = Lighting.Brightness,
    GlobalShadows = Lighting.GlobalShadows,
    ClockTime = Lighting.ClockTime,
    FogStart = Lighting.FogStart,
    FogEnd = Lighting.FogEnd,
    FogColor = Lighting.FogColor,
    AtmosphereData = {},
}

local function captureOriginalLighting()
    if OriginalLighting.Captured then return end
    OriginalLighting.Captured = true
    OriginalLighting.Ambient = Lighting.Ambient
    OriginalLighting.OutdoorAmbient = Lighting.OutdoorAmbient
    OriginalLighting.Brightness = Lighting.Brightness
    OriginalLighting.GlobalShadows = Lighting.GlobalShadows
    OriginalLighting.ClockTime = Lighting.ClockTime
    OriginalLighting.FogStart = Lighting.FogStart
    OriginalLighting.FogEnd = Lighting.FogEnd
    OriginalLighting.FogColor = Lighting.FogColor

    for _, inst in ipairs(Lighting:GetDescendants()) do
        if inst:IsA("Atmosphere") then
            table.insert(OriginalLighting.AtmosphereData, {
                Instance = inst,
                Density = inst.Density,
                Offset = inst.Offset,
                Haze = inst.Haze,
                Glare = inst.Glare,
            })
        end
    end
end

captureOriginalLighting()

local function applyFullbright(enabled)
    if enabled then
        Lighting.Ambient = Color3.fromRGB(200, 200, 200)
        Lighting.OutdoorAmbient = Color3.fromRGB(210, 210, 210)
        Lighting.Brightness = 2
        Lighting.GlobalShadows = false
    else
        Lighting.Ambient = OriginalLighting.Ambient
        Lighting.OutdoorAmbient = OriginalLighting.OutdoorAmbient
        Lighting.Brightness = OriginalLighting.Brightness
        Lighting.GlobalShadows = OriginalLighting.GlobalShadows
    end
end

local function applyRemoveFog(removed)
    if removed then
        Lighting.FogStart = 1e6
        Lighting.FogEnd = 1e6
        for _, item in ipairs(OriginalLighting.AtmosphereData) do
            if item.Instance and item.Instance.Parent then
                pcall(function()
                    item.Instance.Density = 0
                    item.Instance.Haze = 0
                end)
            end
        end
        for _, inst in ipairs(Lighting:GetDescendants()) do
            if inst:IsA("Atmosphere") then
                pcall(function()
                    inst.Density = 0
                    inst.Haze = 0
                end)
            end
        end
    else
        Lighting.FogStart = OriginalLighting.FogStart
        Lighting.FogEnd = OriginalLighting.FogEnd
        Lighting.FogColor = OriginalLighting.FogColor
        for _, item in ipairs(OriginalLighting.AtmosphereData) do
            if item.Instance and item.Instance.Parent then
                pcall(function()
                    item.Instance.Density = item.Density
                    item.Instance.Offset = item.Offset
                    item.Instance.Haze = item.Haze
                    item.Instance.Glare = item.Glare
                end)
            end
        end
    end
end

if cfg.Fullbright then pcall(applyFullbright, true) end
if cfg.RemoveFog then pcall(applyRemoveFog, true) end

table.insert(Connections, LocalPlayer.Idled:Connect(function()
    if Running and cfg.AntiAFK then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end))

-- // REMOTES & FOLDERS //
local PickUpItemRemote = nil
local AdjustBackpackRemote = nil

pcall(function()
    local remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
    if remotes then
        local interaction = remotes:FindFirstChild("Interaction")
        if interaction then
            PickUpItemRemote = interaction:FindFirstChild("PickUpItem")
        end
        local tools = remotes:FindFirstChild("Tools")
        if tools then
            AdjustBackpackRemote = tools:FindFirstChild("AdjustBackpack")
        end
    end
end)

local DroppedItemsFolder = workspace:FindFirstChild("DroppedItems")
local CharactersFolder = workspace:FindFirstChild("Characters")

-- // MỤC 3: ESP CHỈ DÙNG CHARM MÀU NHẠT XUYÊN TƯỜNG (KHÔNG BOX / KHÔNG CHỮ / KHÔNG MÁU) //
local ZOMBIE_LIGHT_RED  = Color3.fromRGB(255, 130, 140)
local SURVIVOR_LIGHT_BLUE = Color3.fromRGB(130, 215, 255)

local MobHighlightMap = {}
local ItemHighlightMap = {}

local function isSurvivorModel(obj)
    if not obj or not obj:IsA("Model") or obj == LocalPlayer.Character then return false end
    if Players:GetPlayerFromCharacter(obj) ~= nil then
        return true
    end
    local lower = string.lower(obj.Name)
    if string.find(lower, "survivor", 1, true) or string.find(lower, "npc", 1, true) then
        local hum = obj:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then
            return true
        end
    end
    return false
end

local function isZombieModel(obj)
    if not obj or not obj:IsA("Model") or obj == LocalPlayer.Character then return false end
    if isSurvivorModel(obj) then return false end
    local hum = obj:FindFirstChildOfClass("Humanoid")
    local root = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj.PrimaryPart
    if not hum or hum.Health <= 0 or not root then return false end
    return true, hum, root
end

local function setHighlightState(model, hl, enabled, fillColor)
    if not hl or not hl.Parent then return end
    if enabled then
        hl.Adornee = model
        hl.FillColor = fillColor
        hl.OutlineColor = fillColor
        hl.FillTransparency = 0.55
        hl.OutlineTransparency = 0.15
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Enabled = true
    else
        hl.Enabled = false
    end
end

local function clearAllHighlights()
    for _, hl in pairs(MobHighlightMap) do
        if hl and hl.Parent then pcall(function() hl:Destroy() end) end
    end
    table.clear(MobHighlightMap)

    for _, hl in pairs(ItemHighlightMap) do
        if hl and hl.Parent then pcall(function() hl:Destroy() end) end
    end
    table.clear(ItemHighlightMap)
end

local function getItemPart(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj end
    if obj:IsA("Model") or obj:IsA("Tool") then
        local mainPart = obj:FindFirstChild("MainPart", true)
        if mainPart and mainPart:IsA("BasePart") then return mainPart end
        return obj.PrimaryPart or itemHandle(obj) or obj:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

function itemHandle(obj)
    return obj:FindFirstChild("Handle")
end

-- // HỖ TRỢ MOVEMENT (FIX SPEED HACK KHÔNG KHÓA SPRINT / BUFF SAU KHI TẮT) //
local savedCanCollide = {}
local flyBodyVel, flyBodyGyro

local function stopFly()
    if flyBodyVel then pcall(function() flyBodyVel:Destroy() end) flyBodyVel = nil end
    if flyBodyGyro then pcall(function() flyBodyGyro:Destroy() end) flyBodyGyro = nil end
    local _, _, hum = getCharacter()
    if hum and hum.Parent then
        pcall(function() hum.PlatformStand = false end)
    end
end

local function restoreNoClip()
    for part, orig in pairs(savedCanCollide) do
        if part and part.Parent then
            pcall(function() part.CanCollide = orig end)
        end
    end
    table.clear(savedCanCollide)
end

local function resetMovementDefaults()
    stopFly()
    restoreNoClip()
end

table.insert(Connections, UserInputService.JumpRequest:Connect(function()
    if Running and cfg.InfJump then
        local _, _, hum = getCharacter()
        if hum and hum.Health > 0 then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end))

-- ============================================================================
-- GIAO DIỆN GALAXY DARK (TO HƠN BẢN CŨ, NÚT & CHỮ SÁNG MÀU BLUE)
-- ============================================================================
local guiParent = (typeof(gethui) == "function" and gethui()) or CoreGui
local okParent = pcall(function()
    local test = Instance.new("Folder")
    test.Parent = guiParent
    test:Destroy()
end)
if not okParent then
    guiParent = LocalPlayer:WaitForChild("PlayerGui")
end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "SAR_Hub_Galaxy_UI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = guiParent

-- Kích thước to hơn bản cũ (560 x 520)
local MainFrame = Instance.new("Frame")
MainFrame.Name = "GalaxyMain"
MainFrame.Size = UDim2.new(0, 560, 0, 520)
MainFrame.Position = UDim2.new(0, 24, 0.5, -260)
MainFrame.BackgroundColor3 = Color3.fromRGB(9, 12, 28)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 12)

local GalaxyGradient = Instance.new("UIGradient")
GalaxyGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(11, 16, 40)),
    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(16, 14, 44)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 20, 46)),
})
GalaxyGradient.Rotation = 135
GalaxyGradient.Parent = MainFrame

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = Color3.fromRGB(56, 189, 248)
MainStroke.Thickness = 1.4
MainStroke.Parent = MainFrame

local TopBar = Instance.new("Frame")
TopBar.Size = UDim2.new(1, 0, 0, 44)
TopBar.BackgroundColor3 = Color3.fromRGB(14, 22, 48)
TopBar.BorderSizePixel = 0
TopBar.Parent = MainFrame
Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 12)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -96, 1, 0)
Title.Position = UDim2.new(0, 16, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "SAR HUB v17  |  GALAXY DARK EDITION"
Title.TextColor3 = Color3.fromRGB(125, 211, 252)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 16
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TopBar

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 30, 0, 30)
MinBtn.Position = UDim2.new(1, -70, 0, 7)
MinBtn.BackgroundColor3 = Color3.fromRGB(29, 78, 216)
MinBtn.Text = "-"
MinBtn.TextColor3 = Color3.fromRGB(224, 242, 254)
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 18
MinBtn.Parent = TopBar
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 7)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 30, 0, 30)
CloseBtn.Position = UDim2.new(1, -35, 0, 7)
CloseBtn.BackgroundColor3 = Color3.fromRGB(2, 132, 199)
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Color3.fromRGB(240, 249, 255)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 14
CloseBtn.Parent = TopBar
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 7)

do
    local dragging, dragStart, startPos
    table.insert(Connections, TopBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = MainFrame.Position
        end
    end))
    table.insert(Connections, UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))
    table.insert(Connections, UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

-- 5 Tabs tương ứng Mục 1 -> Mục 5
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -24, 0, 36)
TabBar.Position = UDim2.new(0, 12, 0, 52)
TabBar.BackgroundTransparency = 1
TabBar.Parent = MainFrame

local TabLayout = Instance.new("UIListLayout")
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.Padding = UDim.new(0, 6)
TabLayout.Parent = TabBar

local function makeTabBtn(text)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0.2, -4.8, 1, 0)
    btn.BackgroundColor3 = Color3.fromRGB(17, 34, 68)
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(125, 211, 252)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = TabBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    local st = Instance.new("UIStroke")
    st.Color = Color3.fromRGB(56, 189, 248)
    st.Thickness = 1
    st.Parent = btn
    return btn
end

local LootTabBtn   = makeTabBtn("1. Auto Loot")
local AuraTabBtn   = makeTabBtn("2. Kill Aura")
local ESPTabBtn    = makeTabBtn("3. ESP")
local PlayerTabBtn = makeTabBtn("4. Player")
local MiscTabBtn   = makeTabBtn("5. Misc")

local function makePage()
    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, -24, 1, -100)
    page.Position = UDim2.new(0, 12, 0, 94)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 5
    page.ScrollBarImageColor3 = Color3.fromRGB(56, 189, 248)
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Parent = MainFrame

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 7)
    layout.Parent = page
    return page
end

local LootPage   = makePage()
local AuraPage   = makePage()
local ESPPage    = makePage()
local PlayerPage = makePage()
local MiscPage   = makePage()

AuraPage.Visible = false
ESPPage.Visible = false
PlayerPage.Visible = false
MiscPage.Visible = false

local tabMap = {
    Loot   = { Page = LootPage,   Btn = LootTabBtn },
    Aura   = { Page = AuraPage,   Btn = AuraTabBtn },
    ESP    = { Page = ESPPage,    Btn = ESPTabBtn },
    Player = { Page = PlayerPage, Btn = PlayerTabBtn },
    Misc   = { Page = MiscPage,   Btn = MiscTabBtn },
}

local activeTab = "Loot"
local function setActiveTab(name)
    activeTab = name
    for k, item in pairs(tabMap) do
        local isSel = (k == name)
        item.Page.Visible = isSel
        item.Btn.BackgroundColor3 = isSel and Color3.fromRGB(2, 132, 199) or Color3.fromRGB(17, 34, 68)
        item.Btn.TextColor3 = isSel and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(125, 211, 252)
    end
end

setActiveTab("Loot")
LootTabBtn.MouseButton1Click:Connect(function() setActiveTab("Loot") end)
AuraTabBtn.MouseButton1Click:Connect(function() setActiveTab("Aura") end)
ESPTabBtn.MouseButton1Click:Connect(function() setActiveTab("ESP") end)
PlayerTabBtn.MouseButton1Click:Connect(function() setActiveTab("Player") end)
MiscTabBtn.MouseButton1Click:Connect(function() setActiveTab("Misc") end)

local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    TabBar.Visible = not minimized
    for k, item in pairs(tabMap) do
        item.Page.Visible = (not minimized) and (k == activeTab)
    end
    MainFrame.Size = minimized and UDim2.new(0, 560, 0, 44) or UDim2.new(0, 560, 0, 520)
    MinBtn.Text = minimized and "+" or "-"
end)

local UIRefreshers = {}
local function refreshAllUI()
    for _, fn in ipairs(UIRefreshers) do
        pcall(fn)
    end
end

local function addSectionHeader(parent, text)
    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -8, 0, 24)
    lbl.BackgroundTransparency = 1
    lbl.Text = "✦ " .. text
    lbl.TextColor3 = Color3.fromRGB(56, 189, 248)
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = parent
end

local function addToggle(parent, label, getState, setState, colorBadge)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, 36)
    row.BackgroundColor3 = Color3.fromRGB(14, 24, 52)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local rStroke = Instance.new("UIStroke")
    rStroke.Color = Color3.fromRGB(30, 80, 130)
    rStroke.Thickness = 1
    rStroke.Parent = row

    local offsetX = 12
    if colorBadge then
        local swatch = Instance.new("Frame")
        swatch.Size = UDim2.new(0, 16, 0, 16)
        swatch.Position = UDim2.new(0, 12, 0.5, -8)
        swatch.BackgroundColor3 = colorBadge
        swatch.BorderSizePixel = 0
        swatch.Parent = row
        Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 4)
        offsetX = 36
    end

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -(offsetX + 68), 1, 0)
    txt.Position = UDim2.new(0, offsetX, 0, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = Color3.fromRGB(186, 230, 253)
    txt.Font = Enum.Font.GothamSemibold
    txt.TextSize = 13
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 48, 0, 22)
    btn.Position = UDim2.new(1, -58, 0.5, -11)
    btn.Text = ""
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 16, 0, 16)
    knob.BackgroundColor3 = Color3.fromRGB(240, 249, 255)
    knob.Parent = btn
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local function refresh()
        local state = getState()
        btn.BackgroundColor3 = state and Color3.fromRGB(37, 99, 235) or Color3.fromRGB(30, 41, 59)
        knob.Position = state and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
    end

    refresh()
    table.insert(UIRefreshers, refresh)

    btn.MouseButton1Click:Connect(function()
        setState(not getState())
        refresh()
        requestAutoSave()
    end)
end

local function bindConfigToggle(parent, label, configKey, onChanged, colorBadge)
    addToggle(parent, label, function() return cfg[configKey] end, function(v)
        cfg[configKey] = v
        if onChanged then onChanged(v) end
    end, colorBadge)
end

local function addStepper(parent, label, configKey, minVal, maxVal, step, suffix)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -8, 0, 36)
    row.BackgroundColor3 = Color3.fromRGB(14, 24, 52)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
    local rStroke = Instance.new("UIStroke")
    rStroke.Color = Color3.fromRGB(30, 80, 130)
    rStroke.Thickness = 1
    rStroke.Parent = row

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -150, 1, 0)
    txt.Position = UDim2.new(0, 12, 0, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = Color3.fromRGB(186, 230, 253)
    txt.Font = Enum.Font.GothamSemibold
    txt.TextSize = 13
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = row

    local minus = Instance.new("TextButton")
    minus.Size = UDim2.new(0, 28, 0, 24)
    minus.Position = UDim2.new(1, -138, 0.5, -12)
    minus.BackgroundColor3 = Color3.fromRGB(29, 78, 216)
    minus.Text = "-"
    minus.TextColor3 = Color3.fromRGB(240, 249, 255)
    minus.Font = Enum.Font.GothamBold
    minus.TextSize = 15
    minus.Parent = row
    Instance.new("UICorner", minus).CornerRadius = UDim.new(0, 6)

    local valLabel = Instance.new("TextLabel")
    valLabel.Size = UDim2.new(0, 74, 0, 24)
    valLabel.Position = UDim2.new(1, -108, 0.5, -12)
    valLabel.BackgroundTransparency = 1
    valLabel.TextColor3 = Color3.fromRGB(125, 211, 252)
    valLabel.Font = Enum.Font.GothamBold
    valLabel.TextSize = 12
    valLabel.Parent = row

    local plus = Instance.new("TextButton")
    plus.Size = UDim2.new(0, 28, 0, 24)
    plus.Position = UDim2.new(1, -32, 0.5, -12)
    plus.BackgroundColor3 = Color3.fromRGB(29, 78, 216)
    plus.Text = "+"
    plus.TextColor3 = Color3.fromRGB(240, 249, 255)
    plus.Font = Enum.Font.GothamBold
    plus.TextSize = 15
    plus.Parent = row
    Instance.new("UICorner", plus).CornerRadius = UDim.new(0, 6)

    local function refresh()
        local v = math.floor(cfg[configKey] * 100 + 0.5) / 100
        valLabel.Text = tostring(v) .. (suffix or "")
    end

    refresh()
    table.insert(UIRefreshers, refresh)

    minus.MouseButton1Click:Connect(function()
        cfg[configKey] = math.max(minVal, math.floor((cfg[configKey] - step) * 100 + 0.5) / 100)
        refresh()
        requestAutoSave()
    end)
    plus.MouseButton1Click:Connect(function()
        cfg[configKey] = math.min(maxVal, math.floor((cfg[configKey] + step) * 100 + 0.5) / 100)
        refresh()
        requestAutoSave()
    end)
end

local function addButton(parent, text, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -8, 0, 36)
    btn.BackgroundColor3 = Color3.fromRGB(2, 132, 199)
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(240, 249, 255)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    btn.MouseButton1Click:Connect(function() callback(btn) end)
    return btn
end

-- ============================================================================
-- XÂY DỰNG NỘI DUNG TỪNG TAB
-- ============================================================================

-- // TAB 1: AUTO LOOT //
addSectionHeader(LootPage, "AUTO LOOT (THEO WIKI SURVIVE THE APOCALYPSE)")
bindConfigToggle(LootPage, "Loot Item (On/Off)", "LootEnabled")
bindConfigToggle(LootPage, "Loot tất cả item (All Items + Wiki/Pack/Blueprint)", "LootAll")
bindConfigToggle(LootPage, "Loot theo mục đã chọn (Selected Categories)", "LootByCategory")
addStepper(LootPage, "Phạm vi nhặt", "PickupRadius", 6, 120, 4, " st")
addStepper(LootPage, "Độ trễ nhặt", "PickupDelay", 0.05, 1.0, 0.05, "s")

addSectionHeader(LootPage, "DANH SÁCH MỤC LỌC (FUELS / SCRAPS / BATTERIES CẦN BACKPACK)")
local lootCatDefs = {
    { key = "Food",       label = "Đồ ăn (Food)" },
    { key = "Weapons",    label = "Vũ khí (Gun + Melee)" },
    { key = "Medical",    label = "Máu (Medkit + Compounds)" },
    { key = "Fuels",      label = "Xăng (Fuels - Cần cầm Backpack)" },
    { key = "Scraps",     label = "Phế liệu (Scraps - Cần cầm Backpack)" },
    { key = "Batteries",  label = "Pin (Batteries / Battery Pack - Cần cầm Backpack)" },
    { key = "Blueprints", label = "Bản vẽ (Tất cả * Blueprint)" },
    { key = "Other",      label = "Khác (Ammo, Armor [10x], Good/Great Backpack [10x], Tools)" },
}

for _, info in ipairs(lootCatDefs) do
    local cKey = info.key
    addToggle(
        LootPage,
        info.label,
        function() return cfg.LootCategories[cKey] end,
        function(v) cfg.LootCategories[cKey] = v end,
        CATEGORY_COLORS[cKey]
    )
end

addSectionHeader(LootPage, "CHẾ ĐỘ DƯỚI CÙNG AUTO LOOT")
bindConfigToggle(LootPage, "mode (Nhặt không cần Backpack - Chỉ áp dụng Loot tất cả item)", "NoBackpackMode")

-- // TAB 2: KILL AURA (GIỮ NGUYÊN CƠ CHẾ CŨ + THÊM AUTO CLICK) //
addSectionHeader(AuraPage, "KILL AURA & AUTO CLICK")
bindConfigToggle(AuraPage, "Bật Kill Aura (AoE Remote)", "KillAura")
bindConfigToggle(AuraPage, "Auto Click (Không chiếm chuột - Khi Kill Aura đánh & cầm vũ khí)", "AutoClick")
bindConfigToggle(AuraPage, "Tự cầm vũ khí (Auto-Equip)", "AutoEquip")
bindConfigToggle(AuraPage, "Extended Range (+2 studs)", "ExtendedRange")
addStepper(AuraPage, "Tầm đánh (Base Range)", "BaseRange", 4, 32, 2, " st")
addStepper(AuraPage, "Tốc độ đánh (Delay)", "SwingDelay", 0.05, 1.0, 0.05, "s")
addStepper(AuraPage, "Max Targets / Swing", "MaxHitTargets", 4, 100, 4, " mob")
addStepper(AuraPage, "Batch Size", "BatchSize", 2, 50, 2, " mob")
local priorityBtn = addButton(AuraPage, "Ưu tiên: " .. cfg.TargetPriority, function(btn)
    cfg.TargetPriority = (cfg.TargetPriority == "Nearest") and "LowestHP" or "Nearest"
    btn.Text = "Ưu tiên: " .. cfg.TargetPriority
    requestAutoSave()
end)
table.insert(UIRefreshers, function()
    priorityBtn.Text = "Ưu tiên: " .. cfg.TargetPriority
end)

-- // TAB 3: ESP (CHỈ 2 LOẠI: CHARM MÀU NHẠT XUYÊN TƯỜNG + PHẠM VI QUÉT ESP) //
addSectionHeader(ESPPage, "ESP CHARM XUYÊN TƯỜNG (QUÉT LIÊN TỤC)")
bindConfigToggle(ESPPage, "1. Charm màu nhạt (Zombie đỏ nhạt / Survivors xanh nhạt / Item)", "ESPEnabled", function(state)
    if not state then clearAllHighlights() end
end)
addStepper(ESPPage, "2. Phạm vi quét ESP", "ESPMaxDistance", 50, 1500, 50, " st")

-- // TAB 4: PLAYER MOVEMENT //
addSectionHeader(PlayerPage, "PLAYER MOVEMENT")
bindConfigToggle(PlayerPage, "Speed Hack", "SpeedHack", function(state)
    if not state then
        -- Khi tắt SpeedHack, không khóa cứng WalkSpeed để Shift-Sprint / Buff vẫn hoạt động bình thường
        local _, _, h = getCharacter()
        if h and h.WalkSpeed == cfg.WalkSpeed then
            pcall(function() h.WalkSpeed = 16 end)
        end
    end
end)
addStepper(PlayerPage, "Walk Speed", "WalkSpeed", 16, 220, 4, " st/s")
bindConfigToggle(PlayerPage, "Inf Jump", "InfJump")
bindConfigToggle(PlayerPage, "NoClip", "NoClip", function(state)
    if not state then restoreNoClip() end
end)
bindConfigToggle(PlayerPage, "Fly", "Fly", function(state)
    if not state then stopFly() end
end)
addStepper(PlayerPage, "Fly Speed", "FlySpeed", 10, 300, 10, " st/s")
bindConfigToggle(PlayerPage, "Auto Sprint", "AutoSprint")
bindConfigToggle(PlayerPage, "Bunny Hop", "BunnyHop")

-- // TAB 5: MISC + ZONE //
addSectionHeader(MiscPage, "MISC & AUTO SAVE (THEO USERPLAYER)")
local listeningBind = false
local bindBtn
bindBtn = addButton(MiscPage, "Phím tắt ẩn/hiện Menu: " .. getToggleKeyLabel() .. " (Click đổi)", function(btn)
    if listeningBind then
        currentBindIndex = (currentBindIndex % #BINDABLE_KEYS) + 1
        cfg.MenuToggleKey = BINDABLE_KEYS[currentBindIndex].key
        listeningBind = false
        btn.Text = "Phím tắt ẩn/hiện Menu: " .. getToggleKeyLabel() .. " (Click đổi)"
        requestAutoSave()
    else
        listeningBind = true
        btn.Text = "Nhấn phím bất kỳ để bind..."
    end
end)
table.insert(UIRefreshers, function()
    if not listeningBind then
        bindBtn.Text = "Phím tắt ẩn/hiện Menu: " .. getToggleKeyLabel() .. " (Click đổi)"
    end
end)

bindConfigToggle(MiscPage, "Anti-AFK", "AntiAFK")
bindConfigToggle(MiscPage, "Fullbright", "Fullbright", function(state) applyFullbright(state) end)
bindConfigToggle(MiscPage, "Remove Fog", "RemoveFog", function(state) applyRemoveFog(state) end)
bindConfigToggle(MiscPage, "Auto Save Settings (Theo UserPlayer)", "AutoSave", function(state)
    if state then saveConfigNow() end
end)

addButton(MiscPage, "Reset mọi thứ về mặc định", function(btn)
    for k, v in pairs(DEFAULT_CONFIG) do
        cfg[k] = (type(v) == "table") and deepCopy(v) or v
    end
    activeDraftZoneStart = nil
    table.clear(LimitedPickupCount)
    resetMovementDefaults()
    applyFullbright(false)
    applyRemoveFog(false)
    clearAllHighlights()
    clearZoneVisualParts()
    refreshAllUI()
    saveConfigNow()
    btn.Text = "Đã reset toàn bộ về mặc định!"
    task.delay(2, function()
        if btn and btn.Parent then
            btn.Text = "Reset mọi thứ về mặc định"
        end
    end)
end)

addSectionHeader(MiscPage, "ZONE (VÙNG CẤM AUTO LOOT - HÌNH VUÔNG A -> D)")
bindConfigToggle(MiscPage, "See Zone (Hiện vùng xanh lá cây & kéo A->D)", "SeeZone", function()
    updateZoneVisuals()
end)

local zoneListContainer = Instance.new("Frame")
zoneListContainer.Size = UDim2.new(1, -8, 0, 120)
zoneListContainer.BackgroundColor3 = Color3.fromRGB(12, 20, 44)
zoneListContainer.Parent = MiscPage
Instance.new("UICorner", zoneListContainer).CornerRadius = UDim.new(0, 8)
local zStroke = Instance.new("UIStroke")
zStroke.Color = Color3.fromRGB(56, 189, 248)
zStroke.Thickness = 1
zStroke.Parent = zoneListContainer

local zoneScroll = Instance.new("ScrollingFrame")
zoneScroll.Size = UDim2.new(1, -10, 1, -10)
zoneScroll.Position = UDim2.new(0, 5, 0, 5)
zoneScroll.BackgroundTransparency = 1
zoneScroll.ScrollBarThickness = 4
zoneScroll.ScrollBarImageColor3 = Color3.fromRGB(56, 189, 248)
zoneScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
zoneScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
zoneScroll.Parent = zoneListContainer

local zoneListLayout = Instance.new("UIListLayout")
zoneListLayout.Padding = UDim.new(0, 4)
zoneListLayout.Parent = zoneScroll

local function rebuildZoneListUI()
    for _, ch in ipairs(zoneScroll:GetChildren()) do
        if ch:IsA("Frame") then
            ch:Destroy()
        end
    end

    for idx, z in ipairs(cfg.Zones) do
        local itemRow = Instance.new("Frame")
        itemRow.Size = UDim2.new(1, -4, 0, 28)
        itemRow.BackgroundColor3 = Color3.fromRGB(20, 36, 72)
        itemRow.Parent = zoneScroll
        Instance.new("UICorner", itemRow).CornerRadius = UDim.new(0, 6)

        local zLbl = Instance.new("TextLabel")
        zLbl.Size = UDim2.new(1, -68, 1, 0)
        zLbl.Position = UDim2.new(0, 8, 0, 0)
        zLbl.BackgroundTransparency = 1
        zLbl.Text = string.format("%s (%.0fx%.0f)", z.name or ("Zone " .. tostring(idx)), math.abs(z.maxX - z.minX), math.abs(z.maxZ - z.minZ))
        zLbl.TextColor3 = Color3.fromRGB(186, 230, 253)
        zLbl.Font = Enum.Font.GothamSemibold
        zLbl.TextSize = 11
        zLbl.TextXAlignment = Enum.TextXAlignment.Left
        zLbl.Parent = itemRow

        local delBtn = Instance.new("TextButton")
        delBtn.Size = UDim2.new(0, 54, 0, 22)
        delBtn.Position = UDim2.new(1, -58, 0.5, -11)
        delBtn.BackgroundColor3 = Color3.fromRGB(2, 132, 199)
        delBtn.Text = "Xóa"
        delBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
        delBtn.Font = Enum.Font.GothamBold
        delBtn.TextSize = 11
        delBtn.Parent = itemRow
        Instance.new("UICorner", delBtn).CornerRadius = UDim.new(0, 5)

        delBtn.MouseButton1Click:Connect(function()
            table.remove(cfg.Zones, idx)
            rebuildZoneListUI()
            updateZoneVisuals()
            requestAutoSave()
        end)
    end
end

rebuildZoneListUI()
table.insert(UIRefreshers, rebuildZoneListUI)

local createZoneBtn
createZoneBtn = addButton(MiscPage, "Create Zone (1: Đặt điểm A -> 2: Xác nhận điểm D)", function(btn)
    local _, hrp = getCharacter()
    if not hrp then return end

    if not activeDraftZoneStart then
        activeDraftZoneStart = hrp.Position
        btn.Text = "Đang kéo A -> D... (Bấm lần nữa để xác nhận D)"
        updateZoneVisuals()
    else
        local pA = activeDraftZoneStart
        local pD = hrp.Position
        activeDraftZoneStart = nil

        local minX = math.min(pA.X, pD.X)
        local maxX = math.max(pA.X, pD.X)
        local minZ = math.min(pA.Z, pD.Z)
        local maxZ = math.max(pA.Z, pD.Z)

        -- Đảm bảo vùng vuông tối thiểu 4x4 studs nếu người chơi đứng gần nhau
        if (maxX - minX) < 4 then
            local cx = (minX + maxX) * 0.5
            minX, maxX = cx - 2, cx + 2
        end
        if (maxZ - minZ) < 4 then
            local cz = (minZ + maxZ) * 0.5
            minZ, maxZ = cz - 2, cz + 2
        end

        local nextNum = #cfg.Zones + 1
        table.insert(cfg.Zones, {
            name = "Zone " .. tostring(nextNum),
            minX = minX,
            maxX = maxX,
            minZ = minZ,
            maxZ = maxZ,
            baseY = hrp.Position.Y,
        })

        btn.Text = "Create Zone (1: Đặt điểm A -> 2: Xác nhận điểm D)"
        rebuildZoneListUI()
        updateZoneVisuals()
        requestAutoSave()
    end
end)

-- Lắng nghe phím tắt ẩn/hiện menu
table.insert(Connections, UserInputService.InputBegan:Connect(function(input, gp)
    if not Running then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if listeningBind then
            if input.KeyCode ~= Enum.KeyCode.Unknown then
                cfg.MenuToggleKey = input.KeyCode
                listeningBind = false
                if bindBtn and bindBtn.Parent then
                    bindBtn.Text = "Phím tắt ẩn/hiện Menu: " .. input.KeyCode.Name .. " (Click đổi)"
                end
                requestAutoSave()
            end
            return
        end
        if not gp and input.KeyCode == cfg.MenuToggleKey then
            ScreenGui.Enabled = not ScreenGui.Enabled
        end
    end
end))

-- ============================================================================
-- LOGIC 1: AUTO LOOT (WIKI CATEGORIES + BACKPACK LOCK + 10X CAP + NO-BACKPACK MODE + ZONE)
-- ============================================================================
local function getCandidateNames(obj)
    local names = { tostring(obj.Name or "") }
    if obj.Parent and obj.Parent ~= DroppedItemsFolder then
        table.insert(names, tostring(obj.Parent.Name or ""))
    end
    for _, attr in ipairs({ "DisplayName", "ItemName", "Title", "Label" }) do
        local val = obj:GetAttribute(attr)
        if typeof(val) == "string" and val ~= "" then
            table.insert(names, val)
        end
    end
    return names
end

local function shouldLootObject(obj, part)
    if not obj or not obj.Parent or not part or not part.Parent then
        return false
    end

    -- Không nhặt đồ nằm trong bất kỳ Zone cấm nào
    if isPositionInAnyZone(part.Position) then
        return false
    end

    local names = getCandidateNames(obj)
    local primaryLower = string.lower(names[1] or "")

    -- Kiểm tra giới hạn 10 lần cho Armor và Good Backpack / Great Backpack
    for _, n in ipairs(names) do
        local nl = string.lower(n)
        if isLimitedItemExhausted(nl) then
            return false
        end
    end

    local cat = classifyItemCategory(obj)
    local holdingBackpack = isHoldingBackpack()

    -- Mode đặc biệt ở dưới cùng Auto Loot: chỉ áp dụng cho "Loot tất cả item" (LootAll)
    local bypassBackpackForAll = (cfg.LootAll and cfg.NoBackpackMode)

    -- Yêu cầu cầm Backpack cho 3 mục Fuels / Scraps / Batteries (trừ khi bật NoBackpackMode khi đang LootAll)
    local needsBackpack = (cat == "Fuels" or cat == "Scraps" or cat == "Batteries")
    if needsBackpack and not holdingBackpack and not bypassBackpackForAll then
        return false
    end

    if cfg.LootAll then
        return true
    end

    if cfg.LootByCategory then
        return cfg.LootCategories[cat] == true
    end

    -- Fallback nếu chỉ bật LootEnabled mà chưa bật LootAll hoặc LootByCategory
    return false
end

local recentItemAttempt = setmetatable({}, { __mode = "k" })

local function executePickup(item, part, hrp)
    local now = os.clock()
    if recentItemAttempt[item] and (now - recentItemAttempt[item]) < 0.45 then
        return
    end
    recentItemAttempt[item] = now

    local targets = { item }
    if item.Parent and item.Parent ~= DroppedItemsFolder and (item.Parent:IsA("Model") or item.Parent:IsA("Tool")) then
        table.insert(targets, item.Parent)
    end

    for _, targetObj in ipairs(targets) do
        if cfg.UsePickUpRemote and PickUpItemRemote then
            task.spawn(function()
                pcall(function() PickUpItemRemote:FireServer(targetObj) end)
            end)
        end
        if cfg.UseBackpackRemote and AdjustBackpackRemote then
            task.spawn(function()
                pcall(function() AdjustBackpackRemote:FireServer(targetObj) end)
            end)
        end
        local netRemote = targetObj:FindFirstChild("RequestNetworkOwnership", true)
        if netRemote and netRemote:IsA("RemoteEvent") then
            task.spawn(function()
                pcall(function() netRemote:FireServer() end)
            end)
        end
    end

    if cfg.UseTouch and firetouchinterest and part then
        task.spawn(function()
            pcall(function()
                firetouchinterest(hrp, part, 0)
                task.wait()
                firetouchinterest(hrp, part, 1)
            end)
        end)
    end

    if cfg.UsePrompt and fireproximityprompt then
        local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
            or (item.Parent and item.Parent ~= DroppedItemsFolder and item.Parent:FindFirstChildWhichIsA("ProximityPrompt", true))
        if prompt then
            task.spawn(function()
                pcall(function() fireproximityprompt(prompt) end)
            end)
        end
    end

    for _, n in ipairs(getCandidateNames(item)) do
        recordLimitedItemPickup(string.lower(n))
    end
end

task.spawn(function()
    while Running do
        if cfg.LootEnabled then
            local _, hrp = getCharacter()
            DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")

            if hrp and DroppedItemsFolder then
                local seen = {}
                local candidates = {}

                local function addCandidate(obj)
                    if obj and not seen[obj] then
                        seen[obj] = true
                        table.insert(candidates, obj)
                    end
                end

                for _, child in ipairs(DroppedItemsFolder:GetChildren()) do
                    addCandidate(child)
                    if child:IsA("Model") or child:IsA("Folder") then
                        for _, sub in ipairs(child:GetDescendants()) do
                            if sub:IsA("Model") or sub:IsA("Tool") or sub:IsA("BasePart") then
                                addCandidate(sub)
                            end
                        end
                    end
                end

                for _, item in ipairs(candidates) do
                    local part = getItemPart(item)
                    if part and part.Parent and (hrp.Position - part.Position).Magnitude <= cfg.PickupRadius then
                        if shouldLootObject(item, part) then
                            executePickup(item, part, hrp)
                        end
                    end
                end
            end
        end
        task.wait(cfg.PickupDelay)
    end
end)

-- ============================================================================
-- LOGIC 2: KILL AURA (GIỮ NGUYÊN CƠ CHẾ CŨ) + AUTO CLICK KHÔNG CHIẾM CHUỘT
-- ============================================================================
local function isMeleeWeapon(tool)
    if not tool or not tool:IsA("Tool") then return false end
    return tool:FindFirstChild("HitTargets") ~= nil or tool:FindFirstChild("Swing") ~= nil
end

local function getMeleeWeapon(char, hum)
    local current = char:FindFirstChildOfClass("Tool")
    if isMeleeWeapon(current) then
        return current
    end
    if not cfg.AutoEquip then return nil end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if not backpack then return nil end

    for _, tool in ipairs(backpack:GetChildren()) do
        if isMeleeWeapon(tool) then
            if cfg.WeaponName == "" or string.find(string.lower(tool.Name), string.lower(cfg.WeaponName), 1, true) then
                hum:EquipTool(tool)
                return tool
            end
        end
    end
    return nil
end

local function getMobsInRange(hrp, maxRange)
    local mobs = {}
    CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")
    local container = CharactersFolder or workspace

    for _, obj in ipairs(container:GetChildren()) do
        local ok, hum, root = isZombieModel(obj)
        if ok then
            local dist = (hrp.Position - root.Position).Magnitude
            if dist <= maxRange then
                table.insert(mobs, {
                    Model = obj,
                    Root = root,
                    Distance = dist,
                    Health = hum.Health,
                })
            end
        end
    end

    table.sort(mobs, function(a, b)
        if cfg.TargetPriority == "LowestHP" then
            return a.Health < b.Health
        end
        return a.Distance < b.Distance
    end)

    return mobs
end

local IsActivelyHittingWithWeapon = false

task.spawn(function()
    while Running do
        if cfg.KillAura then
            local char, hrp, hum = getCharacter()
            if char and hrp and hum and hum.Health > 0 then
                local effectiveRange = cfg.BaseRange + (cfg.ExtendedRange and 2 or 0)
                local mobs = getMobsInRange(hrp, effectiveRange)

                if #mobs > 0 then
                    local tool = getMeleeWeapon(char, hum)

                    if tool then
                        IsActivelyHittingWithWeapon = true
                        local swingRemote = tool:FindFirstChild("Swing")
                        local hitRemote = tool:FindFirstChild("HitTargets")

                        local maxTargets = math.max(1, math.floor(cfg.MaxHitTargets or 24))
                        local batchSize = math.max(1, math.min(maxTargets, math.floor(cfg.BatchSize or 12)))
                        local batchDelay = math.max(0.01, tonumber(cfg.BatchInterval) or 0.04)

                        local targetModels = {}
                        local limit = math.min(#mobs, maxTargets)
                        for i = 1, limit do
                            local mObj = mobs[i].Model
                            if mObj and mObj.Parent then
                                table.insert(targetModels, mObj)
                            end
                        end

                        if #targetModels > 0 then
                            if swingRemote and swingRemote:IsA("RemoteEvent") then
                                pcall(function() swingRemote:FireServer() end)
                            end

                            if hitRemote and hitRemote:IsA("RemoteEvent") then
                                for startIdx = 1, #targetModels, batchSize do
                                    if not Running or not cfg.KillAura then break end
                                    local chunk = {}
                                    local endIdx = math.min(startIdx + batchSize - 1, #targetModels)
                                    for idx = startIdx, endIdx do
                                        local candidate = targetModels[idx]
                                        local okMob, mHum = isZombieModel(candidate)
                                        if okMob and mHum.Health > 0 then
                                            table.insert(chunk, candidate)
                                        end
                                    end
                                    if #chunk > 0 then
                                        pcall(function() hitRemote:FireServer(chunk) end)
                                    end
                                    if endIdx < #targetModels then
                                        task.wait(batchDelay)
                                    end
                                end
                            end
                        end

                        task.wait(cfg.SwingDelay)
                    else
                        IsActivelyHittingWithWeapon = false
                        task.wait(0.2)
                    end
                else
                    IsActivelyHittingWithWeapon = false
                    task.wait(0.05)
                end
            else
                IsActivelyHittingWithWeapon = false
                task.wait(0.3)
            end
        else
            IsActivelyHittingWithWeapon = false
            task.wait(0.2)
        end
    end
end)

-- Auto Click không chiếm chuột: chỉ chạy khi KillAura đang gây sát thương cho quái trong phạm vi và đang cầm vũ khí
task.spawn(function()
    while Running do
        if cfg.AutoClick and cfg.KillAura and IsActivelyHittingWithWeapon then
            local char = LocalPlayer.Character
            local equippedTool = char and char:FindFirstChildOfClass("Tool")
            if equippedTool then
                pcall(function()
                    if typeof(equippedTool.Activate) == "function" then
                        equippedTool:Activate()
                    end
                end)
                pcall(function()
                    local vp = Camera.ViewportSize
                    VirtualInputManager:SendMouseButtonEvent(vp.X * 0.5, vp.Y * 0.5, 0, true, game, 1)
                    task.wait(0.03)
                    VirtualInputManager:SendMouseButtonEvent(vp.X * 0.5, vp.Y * 0.5, 0, false, game, 1)
                end)
            end
        end
        task.wait(0.12)
    end
end)

-- ============================================================================
-- LOGIC 3, 4 & 5: ESP LIÊN TỤC (TỰ ĐỘNG ĐỒNG BỘ MỤC MỚI / SPAWN MỚI) + MOVEMENT + ZONE
-- ============================================================================
local MAX_ACTIVE_HIGHLIGHTS = 30
local ESPHolderFolder = Instance.new("Folder")
ESPHolderFolder.Name = "SAR_ESP_Highlights"
ESPHolderFolder.Parent = workspace

local function ensureHighlight(map, keyObj, name)
    local hl = map[keyObj]
    if not hl or not hl.Parent then
        hl = Instance.new("Highlight")
        hl.Name = name
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = ESPHolderFolder
        map[keyObj] = hl
    end
    return hl
end

local function refreshESPContinuous()
    if not cfg.ESPEnabled then
        clearAllHighlights()
        return
    end

    local _, myHRP = getCharacter()
    CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")
    DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")

    local maxRange = math.max(10, tonumber(cfg.ESPMaxDistance) or 450)
    local activeBudget = MAX_ACTIVE_HIGHLIGHTS

    local seenMobs = {}
    local mobCandidates = {}
    local mobContainer = CharactersFolder or workspace

    for _, obj in ipairs(mobContainer:GetChildren()) do
        if obj:IsA("Model") and obj ~= LocalPlayer.Character then
            local root = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj.PrimaryPart
            local hum = obj:FindFirstChildOfClass("Humanoid")
            if root and hum and hum.Health > 0 then
                seenMobs[obj] = true
                local dist = myHRP and (myHRP.Position - root.Position).Magnitude or 0
                if dist <= maxRange then
                    table.insert(mobCandidates, {
                        Model = obj,
                        Dist = dist,
                        Color = isSurvivorModel(obj) and SURVIVOR_LIGHT_BLUE or ZOMBIE_LIGHT_RED,
                    })
                else
                    local hl = MobHighlightMap[obj]
                    if hl then setHighlightState(obj, hl, false, ZOMBIE_LIGHT_RED) end
                end
            end
        end
    end

    table.sort(mobCandidates, function(a, b) return a.Dist < b.Dist end)

    for _, entry in ipairs(mobCandidates) do
        local hl = ensureHighlight(MobHighlightMap, entry.Model, "SAR_MobCharm")
        if activeBudget > 0 then
            activeBudget = activeBudget - 1
            setHighlightState(entry.Model, hl, true, entry.Color)
        else
            setHighlightState(entry.Model, hl, false, entry.Color)
        end
    end

    for m, hl in pairs(MobHighlightMap) do
        if not seenMobs[m] or not m.Parent then
            if hl and hl.Parent then pcall(function() hl:Destroy() end) end
            MobHighlightMap[m] = nil
        end
    end

    local seenItems = {}
    local itemCandidates = {}
    if DroppedItemsFolder then
        for _, item in ipairs(DroppedItemsFolder:GetChildren()) do
            local part = getItemPart(item)
            if part and part.Parent then
                seenItems[item] = true
                local dist = myHRP and (myHRP.Position - part.Position).Magnitude or 0
                local _, catColor = classifyItemCategory(item)
                if dist <= maxRange then
                    table.insert(itemCandidates, {
                        Item = item,
                        Dist = dist,
                        Color = catColor,
                    })
                else
                    local hl = ItemHighlightMap[item]
                    if hl then setHighlightState(item, hl, false, catColor) end
                end
            end
        end
    end

    table.sort(itemCandidates, function(a, b) return a.Dist < b.Dist end)

    for _, entry in ipairs(itemCandidates) do
        local hl = ensureHighlight(ItemHighlightMap, entry.Item, "SAR_ItemCharm")
        if activeBudget > 0 then
            activeBudget = activeBudget - 1
            setHighlightState(entry.Item, hl, true, entry.Color)
        else
            setHighlightState(entry.Item, hl, false, entry.Color)
        end
    end

    for it, hl in pairs(ItemHighlightMap) do
        if not seenItems[it] or not it.Parent then
            if hl and hl.Parent then pcall(function() hl:Destroy() end) end
            ItemHighlightMap[it] = nil
        end
    end
end

-- Gắn listener ChildAdded trực tiếp trên Characters và DroppedItems để quái/item mới spawn lập tức có ESP
local function attachContinuousSpawnWatchers()
    CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")
    DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")
    if CharactersFolder then
        table.insert(Connections, CharactersFolder.ChildAdded:Connect(function()
            if Running and cfg.ESPEnabled then
                task.defer(function() pcall(refreshESPContinuous) end)
            end
        end))
    end
    if DroppedItemsFolder then
        table.insert(Connections, DroppedItemsFolder.ChildAdded:Connect(function()
            if Running and cfg.ESPEnabled then
                task.defer(function() pcall(refreshESPContinuous) end)
            end
        end))
    end
end

attachContinuousSpawnWatchers()

-- Quét ESP liên tục mỗi nhịp để quái spawn mới hoặc di chuyển luôn có ESP
task.spawn(function()
    while Running do
        if cfg.ESPEnabled then
            pcall(refreshESPContinuous)
        end
        task.wait(0.15)
    end
end)

table.insert(Connections, RunService.RenderStepped:Connect(function()
    if not Running then return end

    local char, myHRP, hum = getCharacter()

    if cfg.ESPEnabled then
        pcall(refreshESPContinuous)
    end

    if cfg.SeeZone or activeDraftZoneStart then
        pcall(updateZoneVisuals)
    end

    if char and hum and hum.Health > 0 then
        if cfg.SpeedHack then
            hum.WalkSpeed = cfg.WalkSpeed
        end

        if cfg.AutoSprint and hum.MoveDirection.Magnitude > 0.05 then
            if not cfg.SpeedHack then
                hum.WalkSpeed = math.max(hum.WalkSpeed, 24)
            end
            pcall(function()
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, game)
            end)
        end

        if cfg.BunnyHop and hum.MoveDirection.Magnitude > 0.05 then
            local state = hum:GetState()
            if state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.Landed then
                hum:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end

        if cfg.NoClip then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then
                    if savedCanCollide[part] == nil then
                        savedCanCollide[part] = part.CanCollide
                    end
                    part.CanCollide = false
                end
            end
        elseif next(savedCanCollide) ~= nil then
            restoreNoClip()
        end

        if cfg.Fly and myHRP then
            if not flyBodyVel or not flyBodyVel.Parent then
                flyBodyVel = Instance.new("BodyVelocity")
                flyBodyVel.Name = "SAR_FlyVel"
                flyBodyVel.MaxForce = Vector3.new(1e5, 1e5, 1e5)
                flyBodyVel.Parent = myHRP
            end
            if not flyBodyGyro or not flyBodyGyro.Parent then
                flyBodyGyro = Instance.new("BodyGyro")
                flyBodyGyro.Name = "SAR_FlyGyro"
                flyBodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
                flyBodyGyro.P = 3000
                flyBodyGyro.Parent = myHRP
            end
            hum.PlatformStand = true
            local dir = Vector3.zero
            local camLook = Camera.CFrame.LookVector
            local camRight = Camera.CFrame.RightVector
            local forward = Vector3.new(camLook.X, 0, camLook.Z)
            local right = Vector3.new(camRight.X, 0, camRight.Z)
            if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + forward end
            if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - forward end
            if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + right end
            if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - right end
            if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.yAxis end
            if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.yAxis end
            if dir.Magnitude > 0.01 then
                dir = dir.Unit
            elseif hum.MoveDirection.Magnitude > 0.05 then
                dir = hum.MoveDirection.Unit
            end
            flyBodyVel.Velocity = dir * cfg.FlySpeed
            flyBodyGyro.CFrame = CFrame.lookAt(myHRP.Position, myHRP.Position + Vector3.new(camLook.X, camLook.Y * 0.4, camLook.Z))
        elseif flyBodyVel or flyBodyGyro then
            stopFly()
        end
    end
end))

-- // DỌN DẸP //
local function cleanup()
    Running = false
    if cfg.AutoSave then
        pcall(saveConfigNow)
    end
    pcall(function()
        resetMovementDefaults()
        applyFullbright(false)
        applyRemoveFog(false)
        clearAllHighlights()
        clearZoneVisualParts()
    end)
    for _, conn in ipairs(Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(Connections)
    if ZoneVisualsFolder and ZoneVisualsFolder.Parent then
        pcall(function() ZoneVisualsFolder:Destroy() end)
    end
    if ESPHolderFolder and ESPHolderFolder.Parent then
        pcall(function() ESPHolderFolder:Destroy() end)
    end
    if ScreenGui then pcall(function() ScreenGui:Destroy() end) end
end

getgenv().SAR_Hub_Cleanup = cleanup
CloseBtn.MouseButton1Click:Connect(cleanup)

if not loadedSavedConfig and cfg.AutoSave then
    pcall(saveConfigNow)
end

print("[SAR Hub v17] Galaxy Dark UI Loaded for UserId: " .. tostring(LocalPlayer.UserId))
