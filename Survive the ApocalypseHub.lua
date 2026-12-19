-- ============================================================================
-- SAR_Hub_v53.lua - Galaxy Dark UI + Full Wiki/Log Auto Loot (Fuel Unlocked, No 10x Limit, No Backpack Check)
--                     + Keep Zone Exclusion Only (All Items / Selected Categories)
--                     + Instant Full-Map ESP + Clean Kill Aura
--                     + Linked Speed Hack + Pulse Speed Boost + Zone
-- Game: Survive the Apocalypse (PlaceId: 80541014082159)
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
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

local CONFIG_FILE = "SAR_Hub_User_" .. tostring(LocalPlayer.UserId) .. ".json"
local canSaveFiles = (typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function")

-- // MẶC ĐỊNH: TẤT CẢ CHỨC NĂNG TẮT (OFF) CHO NGƯỜI MỚI CHẠY //
local DEFAULT_CONFIG = {
    AutoSave = true,

    -- Mục 1: Auto Loot
    LootEnabled = false,
    LootAll = false,
    LootByCategory = false,
    NoBackpackMode = false,
    PickupRadius = 28,
    PickupDelay = 0.04,
    UsePickUpRemote = true,
    UseBackpackRemote = true,
    UseTouch = true,
    UsePrompt = true,

    LootCategories = {
        Scrap = false,
        Ammo = false,
        Batteries = false,
        Guns = false,
        Melees = false,
        Throwables = false,
        Armor = false,
        Backpacks = false,
        Medicals = false,
        Compounds = false,
        Foods = false,
        Fuels = false,
        AlienMaterials = false,
        Tools = false,
        Blueprints = false,
    },
    Zones = {},

    -- Mục 2: Kill Aura
    KillAura = false,
    FastSwing = false,          -- Vung vũ khí cận chiến nhanh hơn (giống Fast Reload)
    SwingSpeedBonus = 50,       -- Giảm % hồi chiêu / tăng tốc độ vung vũ khí (10% - 85%)
    ShotAuraAiEnabled = false,  -- Dòng 1: ShotAura + Ai (tự bắn đầu zombie/mob thoáng tầm nhìn gần nhất)
    ShotAuraRange = 140,        -- Dòng 2: Phạm vi bắn zombie xa hơn (tương tự tầm ESP)
    ShotFollowEnabled = false,  -- Mục 3: Đi theo sau người chơi khi vượt mốc khoảng cách
    ShotFollowDistance = 50,    -- Mục 4: Ngưỡng khoảng cách (ví dụ 50 -> >50 mới bám theo, <=50 tự do né/shot)
    ShotStopToShoot = true,     -- Dừng lại để bắn khi thấy zombie trong tầm ngắm, hết quái mới quay lại bám player
    ShotEvadeEnabled = true,    -- Tự né zombie khi bị áp sát trong vùng nguy hiểm
    ShotEvadeRadius = 16,       -- Bán kính quét zombie nguy hiểm cần né
    ShotSpamJump = true,        -- Spam nhảy liên tục khi né zombie áp sát
    TargetPriority = "Nearest", -- "Nearest" | "LowestHP"
    AutoEquip = false,
    WeaponName = "",
    ExtendedRange = true,
    BaseRange = 24,
    SwingDelay = 0.12,
    MaxHitTargets = 24,
    BatchSize = 12,
    BatchInterval = 0.04,

    -- Mục 3: ESP Toàn Diện (Bật 1 lần hiển thị ngay toàn bản đồ)
    ESPEnabled = false,
    ESPMaxDistance = 2500,
    ESPShowLabels = true,
    ESPShowDistance = true,
    ESPShowChams = true,
    ESPShowHealth = true,
    ESPCategories = {
        Zombie = false,
        Player = false,
        Gun = false,
        Melee = false,
        Medical = false,
        Armor = false,
        Food = false,
        Fuel = false,
        Scrap = false,
        Batteries = false,
        Ammo = false,
        Blueprints = false,
        Utilities = false,
        Structures = false,
    },

    -- Mục 4: Player Movement (Speed Hack liên kết Pulse Speed Boost)
    SpeedHack = false,
    WalkSpeed = 26,
    PulseSpeed = false,
    PulseWalkSpeed = 40,
    PulseActiveTime = 2.0,
    PulseRestTime = 2.0,
    InfJump = false,
    NoClip = false,
    Fly = false,
    FlySpeed = 50,
    FastReload = false,
    ReloadSpeedBonus = 50, -- Giảm 50% thời gian thay đạn (mặc định 50%, chỉnh 10% - 85%)
    AutoSprint = false,
    BunnyHop = false,

    -- Mục 5: Misc + Zone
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

-- // GIỚI HẠN 10 LẦN & KIỂM TRA SỞ HỮU CHO ARMOR / BACKPACK / GAS MASK //
local LimitedPickupCount = {}
local BlacklistedEquipInstances = setmetatable({}, { __mode = "k" })
local MAX_LIMITED_PICKUPS = 10

local function getLimitedEquipGroup(obj)
    if not obj then return nil end
    local lowerName = string.lower(tostring(obj.Name or ""))
    local itemTypeAttr = string.lower(tostring(obj:GetAttribute("ItemType") or ""))
    local toolTypeAttr = string.lower(tostring(obj:GetAttribute("ToolType") or ""))

    if itemTypeAttr == "gasmask" or string.find(lowerName, "gas mask", 1, true) then
        return "GasMask"
    end
    if string.find(lowerName, "great backpack", 1, true) then
        return "GreatBackpack"
    end
    if string.find(lowerName, "good backpack", 1, true) then
        return "GoodBackpack"
    end
    if toolTypeAttr == "backpack" or string.find(lowerName, "backpack", 1, true) then
        return "StandardBackpack"
    end
    if itemTypeAttr == "armor"
        or string.find(lowerName, "armor", 1, true)
        or string.find(lowerName, "helmet", 1, true)
        or string.find(lowerName, "vest", 1, true)
        or string.find(lowerName, "kevlar", 1, true)
        or string.find(lowerName, "hazmat", 1, true) then
        return "Armor"
    end
    return nil
end

local function isLimitedEquipAlreadyOwned(group)
    if not group then return false end
    local containers = { LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack") }

    for _, container in ipairs(containers) do
        if container then
            for _, child in ipairs(container:GetChildren()) do
                local childGroup = getLimitedEquipGroup(child)
                if childGroup == group then
                    return true
                end
                if group == "GoodBackpack" and childGroup == "GreatBackpack" then
                    return true
                end
                if group == "StandardBackpack" and (childGroup == "GoodBackpack" or childGroup == "GreatBackpack") then
                    return true
                end
            end
        end
    end

    local char = LocalPlayer.Character
    if char then
        if group == "GasMask" and (char:GetAttribute("HasGasMask") == true or char:GetAttribute("GasMask") == true) then
            return true
        end
        if group == "Armor" then
            local armorVal = char:GetAttribute("Armor") or char:GetAttribute("ArmorTier")
            if (typeof(armorVal) == "number" and armorVal > 0) or (typeof(armorVal) == "string" and armorVal ~= "") then
                return true
            end
        end
    end

    return false
end

local function isLimitedEquipBlocked(_obj)
    -- Đã loại bỏ hoàn toàn chặn đồ giới hạn 10x & kiểm tra sở hữu theo yêu cầu
    return false
end

local function recordLimitedEquipAttempt(_obj)
    -- Đã loại bỏ đếm giới hạn 10x
end

-- // LƯU / TẢI SETTINGS THEO USERPLAYER //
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
    if not ok or not encoded then return false, "Lỗi mã hóa JSON" end
    local okWrite, err = pcall(writefile, CONFIG_FILE, encoded)
    if not okWrite then return false, tostring(err) end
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
                        if cfg[k][subK] ~= nil then
                            cfg[k][subK] = subV
                        end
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

-- // PHÍM BIND MENU //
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

-- // BẢNG MÀU ĐẬM NỔI BẬT CHO AUTO LOOT & ESP //
local ESP_COLORS = {
    Zombie     = Color3.fromRGB(255, 65, 75),
    Player     = Color3.fromRGB(56, 189, 248),
    Gun        = Color3.fromRGB(255, 95, 95),
    Melee      = Color3.fromRGB(255, 145, 60),
    Medical    = Color3.fromRGB(50, 235, 130),
    Armor      = Color3.fromRGB(95, 165, 255),
    Food       = Color3.fromRGB(145, 240, 75),
    Fuel       = Color3.fromRGB(255, 210, 45),
    Scrap      = Color3.fromRGB(75, 210, 255),
    Batteries  = Color3.fromRGB(85, 250, 195),
    Ammo       = Color3.fromRGB(255, 175, 75),
    Blueprints = Color3.fromRGB(195, 110, 255),
    Utilities  = Color3.fromRGB(220, 230, 255),
    Structures = Color3.fromRGB(255, 115, 215),
}

local LOOT_COLORS = {
    Scrap          = ESP_COLORS.Scrap,
    Ammo           = ESP_COLORS.Ammo,
    Batteries      = ESP_COLORS.Batteries,
    Guns           = ESP_COLORS.Gun,
    Melees         = ESP_COLORS.Melee,
    Throwables     = Color3.fromRGB(251, 113, 133),
    Armor          = ESP_COLORS.Armor,
    Backpacks      = Color3.fromRGB(168, 162, 255),
    Medicals       = ESP_COLORS.Medical,
    Compounds      = Color3.fromRGB(52, 211, 153),
    Foods          = ESP_COLORS.Food,
    Fuels          = ESP_COLORS.Fuel,
    AlienMaterials = Color3.fromRGB(217, 70, 239),
    Tools          = ESP_COLORS.Utilities,
    Blueprints     = ESP_COLORS.Blueprints,
}

local KEYWORDS = {
    Fuel = {
        "fuel", "regular fuel", "refined fuel", "nuclear fuel", "gasoline", "petrol", "diesel",
        "jerrycan", "kerosene", "propane", "butane", "ethanol", "biofuel", "jet fuel"
    },
    AlienMaterials = {
        "yellow alien crystal", "blue alien crystal", "green alien crystal",
        "purple alien crystal", "orange alien crystal", "alien crystal",
        "alien component", "alien material", "alien scrap", "alien core",
        "dark matter", "uranium"
    },
    Blueprints = {
        "blueprint", "barbed wire", "landmine", "electric fence", "bear trap", "spike trap",
        "turret blueprint", "generator blueprint", "workbench blueprint", "wall blueprint",
        "tesla coil blueprint", "bản vẽ"
    },
    Batteries = {
        "battery pack", "battery", "car battery", "large battery", "super battery",
        "alien battery", "power cell", "energy cell", "gói pin", "cell"
    },
    Ammo = {
        "ammo box", "pistol ammo", "medium ammo", "long ammo", "heavy ammo",
        "sniper ammo", "explosive ammo", "shells", "ammo", "bullet", "arrow"
    },
    Medicals = {
        "advanced medkit", "medkit", "bandage", "first aid"
    },
    Compounds = {
        "compound r", "compound i", "compound s", "recovery compound", "compound",
        "stimpack", "adrenaline", "radiation pill", "syringe", "painkiller",
        "antidote", "vaccine"
    },
    Foods = {
        "golden carrot", "carrot", "bloxy cola", "bloxiade", "chips", "beans",
        "can of beans", "mre", "birthday cake", "cake", "cola", "soda",
        "water bottle", "water", "juice", "food", "bread", "apple", "meat",
        "steak", "burger", "pizza", "soup", "snack", "energy bar", "ration", "berry"
    },
    Backpacks = {
        "basic backpack", "default backpack", "good backpack", "great backpack",
        "small backpack", "military backpack", "backpack"
    },
    Armor = {
        "light armor", "medium armor", "heavy armor", "power armor", "riot armor",
        "military armor", "armor", "gas mask", "birthday hat", "hazmat suit",
        "helmet", "vest", "kevlar"
    },
    Tools = {
        "repair hammer", "upgrade hammer", "wrench", "military keycard", "keycard",
        "basic turret", "heavy turret", "vehicle storage", "self-repair device",
        "plow", "night vision", "flashlight", "binoculars", "radar", "repair kit",
        "car engine", "car wheel"
    },
    Throwables = {
        "tear gas", "smoke grenade", "flashbang", "molotov", "pipe bomb",
        "dynamite", "c4", "acid potion", "ice potion", "weakening potion", "grenade"
    },
    Guns = {
        "grenade launcher", "rocket launcher", "explosive crossbow", "ion shotgun",
        "freeze ray", "ray gun", "railgun", "flamethrower", "tactical shield",
        "heavy revolver", "heavy sniper", "desert eagle", "combat smg", "assault rifle",
        "double barrel", "auto shotgun", "submachine gun", "hunting rifle", "machine gun",
        "plasma rifle", "laser rifle", "ak-47", "ak 47", "aa-12", "aa 12",
        "medigun", "minigun", "shotgun", "revolver", "pistol", "deagle", "glock",
        "rifle", "sniper", "svd", "uzi", "smg", "lmg", "scar", "mp5", "p90",
        "crossbow", "launcher", "gun"
    },
    Melees = {
        "energy blade", "power hammer", "dark scythe", "scorchblade", "scorchlade",
        "spiked bat", "fire axe", "riot shield", "sledgehammer", "bloodthirster",
        "chainsaw", "trident", "katana", "crowbar", "hatchet", "scythe", "mace",
        "machete", "cleaver", "pickaxe", "shovel", "lead pipe", "dagger", "spear",
        "knife", "sword", "hammer", "axe", "bat", "club", "pan", "melee"
    },
    Scrap = {
        "reactor component", "refined metal", "exhaust pipe", "exhaustpipe",
        "satellite dish", "metal sheet", "copper wire", "circuit board",
        "motherboard", "microchip", "engine part", "screws", "screw", "scraps", "scrap",
        "tray", "spatula", "dumbell", "dumbbell", "bucket", "watch", "tv", "ac",
        "metal", "wood", "plank", "log", "stone", "rock", "iron", "steel", "copper",
        "cloth", "fabric", "wire", "tape", "gear", "spring", "pipe", "bolt", "nail"
    },
}

local function matchKeywordList(lowerName, listKey)
    local list = KEYWORDS[listKey]
    if not list then return false end
    for _, kw in ipairs(list) do
        if string.find(lowerName, kw, 1, true) then
            return true
        end
    end
    return false
end

local function isFuelObject(itemObj)
    if not itemObj then return false end
    local lowerName = string.lower(tostring(itemObj.Name or ""))
    local itemTypeAttr = string.lower(tostring(itemObj:GetAttribute("ItemType") or ""))
    return itemTypeAttr == "fuel" or matchKeywordList(lowerName, "Fuel")
end

local function classifyWikiCategory(itemObj)
    if not itemObj then return "Tools" end
    local lowerName = string.lower(tostring(itemObj.Name or ""))
    local itemTypeAttr = string.lower(tostring(itemObj:GetAttribute("ItemType") or ""))
    local toolTypeAttr = string.lower(tostring(itemObj:GetAttribute("ToolType") or ""))
    local attachTypeAttr = string.lower(tostring(itemObj:GetAttribute("AttachmentType") or ""))

    -- 1. Fuels (ưu tiên tuyệt đối để luôn dùng cơ chế AdjustBackpack riêng)
    if itemTypeAttr == "fuel" or matchKeywordList(lowerName, "Fuel") then
        return "Fuels"
    end
    -- 2. Alien Materials (kiểm tra trước Scrap để Alien Crystal / Alien Component không bị lẫn vào Scrap)
    if matchKeywordList(lowerName, "AlienMaterials") then
        return "AlienMaterials"
    end
    -- 3. Blueprints
    if toolTypeAttr == "blueprint" or matchKeywordList(lowerName, "Blueprints") then
        return "Blueprints"
    end
    -- 4. Batteries
    if matchKeywordList(lowerName, "Batteries") then
        return "Batteries"
    end
    -- 5. Ammo (kiểm tra trước Guns để Pistol Ammo không bị nhận nhầm là Pistol)
    if itemTypeAttr == "ammo" or matchKeywordList(lowerName, "Ammo") then
        return "Ammo"
    end
    -- 6. Medicals (riêng biệt: Medkit, Advanced Medkit, Bandage)
    if matchKeywordList(lowerName, "Medicals") then
        return "Medicals"
    end
    -- 7. Compounds (riêng biệt: Compound R/I/S, Recovery Compound...)
    if matchKeywordList(lowerName, "Compounds") or toolTypeAttr == "medical" then
        return "Compounds"
    end
    -- 8. Foods
    if itemTypeAttr == "food" or matchKeywordList(lowerName, "Foods") then
        return "Foods"
    end
    -- 9. Backpacks
    if toolTypeAttr == "backpack" or matchKeywordList(lowerName, "Backpacks") then
        return "Backpacks"
    end
    -- 10. Armor & Wearables (Light/Medium/Heavy/Power Armor, Gas Mask, Birthday Hat)
    if itemTypeAttr == "armor" or itemTypeAttr == "gasmask" or matchKeywordList(lowerName, "Armor") then
        return "Armor"
    end
    -- 11. Tools (kiểm tra trước Melees để Repair Hammer / Wrench không bị nhận nhầm thành Melee)
    if toolTypeAttr == "carattachment" or toolTypeAttr == "upgradehammer" or attachTypeAttr ~= "" or matchKeywordList(lowerName, "Tools") then
        return "Tools"
    end
    -- 12. Guns (kiểm tra trước Throwables để Grenade Launcher thuộc Guns thay vì Throwables)
    if toolTypeAttr == "gun" or matchKeywordList(lowerName, "Guns") then
        return "Guns"
    end
    -- 13. Throwables
    if toolTypeAttr == "throwable" or matchKeywordList(lowerName, "Throwables") then
        return "Throwables"
    end
    -- 14. Melees
    if toolTypeAttr == "melee" or matchKeywordList(lowerName, "Melees") then
        return "Melees"
    end
    -- 15. Scrap
    if itemTypeAttr == "resource" or matchKeywordList(lowerName, "Scrap") then
        return "Scrap"
    end

    return "Tools"
end

local function classifyDetailedItem(itemObj)
    local wikiCat = classifyWikiCategory(itemObj)
    if wikiCat == "Fuels" then return "Fuel", ESP_COLORS.Fuel end
    if wikiCat == "Blueprints" then return "Blueprints", ESP_COLORS.Blueprints end
    if wikiCat == "Batteries" then return "Batteries", ESP_COLORS.Batteries end
    if wikiCat == "Scrap" or wikiCat == "AlienMaterials" then return "Scrap", ESP_COLORS.Scrap end
    if wikiCat == "Medicals" or wikiCat == "Compounds" then return "Medical", ESP_COLORS.Medical end
    if wikiCat == "Foods" then return "Food", ESP_COLORS.Food end
    if wikiCat == "Armor" then return "Armor", ESP_COLORS.Armor end
    if wikiCat == "Ammo" then return "Ammo", ESP_COLORS.Ammo end
    if wikiCat == "Guns" then return "Gun", ESP_COLORS.Gun end
    if wikiCat == "Melees" or wikiCat == "Throwables" then return "Melee", ESP_COLORS.Melee end
    return "Utilities", ESP_COLORS.Utilities
end

local function classifyLootCategory(itemObj)
    local wikiCat = classifyWikiCategory(itemObj)
    return wikiCat, (LOOT_COLORS[wikiCat] or ESP_COLORS.Utilities)
end

-- // NHÂN VẬT & BALO //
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
local activeDraftZoneStart = nil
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

    local _, hrp = getCharacter()
    if activeDraftZoneStart and hrp then
        if not DraftZonePart or not DraftZonePart.Parent then
            DraftZonePart = makeZoneGreenPart("SAR_DraftZone")
        end
        local minX = math.min(activeDraftZoneStart.X, hrp.Position.X)
        local maxX = math.max(activeDraftZoneStart.X, hrp.Position.X)
        local minZ = math.min(activeDraftZoneStart.Z, hrp.Position.Z)
        local maxZ = math.max(activeDraftZoneStart.Z, hrp.Position.Z)
        DraftZonePart.Size = Vector3.new(math.max(2, maxX - minX), 5.5, math.max(2, maxZ - minZ))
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

-- // LIGHTING (KHÓA CỨNG FULLBRIGHT & REMOVE FOG CHỐNG GAME RESET THỜI TIẾT / NGÀY ĐÊM) //
local OriginalLighting = {
    Captured = false,
    Ambient = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient,
    Brightness = Lighting.Brightness,
    GlobalShadows = Lighting.GlobalShadows,
    ClockTime = Lighting.ClockTime,
    ExposureCompensation = Lighting.ExposureCompensation,
    ColorShift_Top = Lighting.ColorShift_Top,
    ColorShift_Bottom = Lighting.ColorShift_Bottom,
    FogStart = Lighting.FogStart,
    FogEnd = Lighting.FogEnd,
    FogColor = Lighting.FogColor,
    AtmosphereData = {},
    ColorCorrectionData = {},
}

local function captureOriginalLighting()
    if OriginalLighting.Captured then return end
    OriginalLighting.Captured = true
    OriginalLighting.Ambient = Lighting.Ambient
    OriginalLighting.OutdoorAmbient = Lighting.OutdoorAmbient
    OriginalLighting.Brightness = Lighting.Brightness
    OriginalLighting.GlobalShadows = Lighting.GlobalShadows
    OriginalLighting.ClockTime = Lighting.ClockTime
    OriginalLighting.ExposureCompensation = Lighting.ExposureCompensation
    OriginalLighting.ColorShift_Top = Lighting.ColorShift_Top
    OriginalLighting.ColorShift_Bottom = Lighting.ColorShift_Bottom
    OriginalLighting.FogStart = Lighting.FogStart
    OriginalLighting.FogEnd = Lighting.FogEnd
    OriginalLighting.FogColor = Lighting.FogColor

    for _, inst in ipairs(Lighting:GetDescendants()) do
        if inst:IsA("Atmosphere") then
            OriginalLighting.AtmosphereData[inst] = {
                Density = inst.Density,
                Offset = inst.Offset,
                Haze = inst.Haze,
                Glare = inst.Glare,
            }
        elseif inst:IsA("ColorCorrectionEffect") then
            OriginalLighting.ColorCorrectionData[inst] = {
                Brightness = inst.Brightness,
                Contrast = inst.Contrast,
                TintColor = inst.TintColor,
            }
        end
    end
end

captureOriginalLighting()

local isApplyingLightingGuard = false

local function enforceFullbrightNow()
    if isApplyingLightingGuard then return end
    isApplyingLightingGuard = true
    pcall(function()
        Lighting.Ambient = Color3.fromRGB(215, 215, 215)
        Lighting.OutdoorAmbient = Color3.fromRGB(220, 220, 220)
        Lighting.Brightness = 2.2
        Lighting.GlobalShadows = false
        Lighting.ClockTime = 14
        Lighting.ExposureCompensation = 0.15
        Lighting.ColorShift_Top = Color3.fromRGB(0, 0, 0)
        Lighting.ColorShift_Bottom = Color3.fromRGB(0, 0, 0)

        for _, inst in ipairs(Lighting:GetDescendants()) do
            if inst:IsA("ColorCorrectionEffect") then
                if OriginalLighting.ColorCorrectionData[inst] == nil then
                    OriginalLighting.ColorCorrectionData[inst] = {
                        Brightness = inst.Brightness,
                        Contrast = inst.Contrast,
                        TintColor = inst.TintColor,
                    }
                end
                if inst.Brightness < 0 then
                    inst.Brightness = 0
                end
                inst.TintColor = Color3.fromRGB(255, 255, 255)
            end
        end
    end)
    isApplyingLightingGuard = false
end

local function applyFullbright(enabled)
    if enabled then
        enforceFullbrightNow()
    else
        isApplyingLightingGuard = true
        pcall(function()
            Lighting.Ambient = OriginalLighting.Ambient
            Lighting.OutdoorAmbient = OriginalLighting.OutdoorAmbient
            Lighting.Brightness = OriginalLighting.Brightness
            Lighting.GlobalShadows = OriginalLighting.GlobalShadows
            Lighting.ClockTime = OriginalLighting.ClockTime
            Lighting.ExposureCompensation = OriginalLighting.ExposureCompensation
            Lighting.ColorShift_Top = OriginalLighting.ColorShift_Top
            Lighting.ColorShift_Bottom = OriginalLighting.ColorShift_Bottom

            for inst, saved in pairs(OriginalLighting.ColorCorrectionData) do
                if inst and inst.Parent then
                    inst.Brightness = saved.Brightness
                    inst.Contrast = saved.Contrast
                    inst.TintColor = saved.TintColor
                end
            end
        end)
        isApplyingLightingGuard = false
    end
end

local function enforceRemoveFogNow()
    if isApplyingLightingGuard then return end
    isApplyingLightingGuard = true
    pcall(function()
        Lighting.FogStart = 1e6
        Lighting.FogEnd = 1e6

        for _, inst in ipairs(Lighting:GetDescendants()) do
            if inst:IsA("Atmosphere") then
                if OriginalLighting.AtmosphereData[inst] == nil then
                    OriginalLighting.AtmosphereData[inst] = {
                        Density = inst.Density,
                        Offset = inst.Offset,
                        Haze = inst.Haze,
                        Glare = inst.Glare,
                    }
                end
                inst.Density = 0
                inst.Haze = 0
                inst.Glare = 0
            elseif inst:IsA("Clouds") then
                inst.Cover = 0
                inst.Density = 0
            end
        end
    end)
    isApplyingLightingGuard = false
end

local function applyRemoveFog(removed)
    if removed then
        enforceRemoveFogNow()
    else
        isApplyingLightingGuard = true
        pcall(function()
            Lighting.FogStart = OriginalLighting.FogStart
            Lighting.FogEnd = OriginalLighting.FogEnd
            Lighting.FogColor = OriginalLighting.FogColor

            for inst, saved in pairs(OriginalLighting.AtmosphereData) do
                if inst and inst.Parent then
                    inst.Density = saved.Density
                    inst.Offset = saved.Offset
                    inst.Haze = saved.Haze
                    inst.Glare = saved.Glare
                end
            end
        end)
        isApplyingLightingGuard = false
    end
end

-- Bắt sự kiện ngay lập tức mỗi khi game đổi thời tiết / chu kỳ ngày đêm / hiệu ứng sương mù
table.insert(Connections, Lighting.Changed:Connect(function()
    if not Running or isApplyingLightingGuard then return end
    if cfg.Fullbright then
        enforceFullbrightNow()
    end
    if cfg.RemoveFog then
        enforceRemoveFogNow()
    end
end))

local function hookLightingEffectGuard(inst)
    if not inst then return end
    if inst:IsA("Atmosphere") or inst:IsA("ColorCorrectionEffect") or inst:IsA("Clouds") then
        table.insert(Connections, inst.Changed:Connect(function()
            if not Running or isApplyingLightingGuard then return end
            if cfg.Fullbright and inst:IsA("ColorCorrectionEffect") then
                enforceFullbrightNow()
            end
            if cfg.RemoveFog and (inst:IsA("Atmosphere") or inst:IsA("Clouds")) then
                enforceRemoveFogNow()
            end
        end))
    end
end

for _, desc in ipairs(Lighting:GetDescendants()) do
    hookLightingEffectGuard(desc)
end

table.insert(Connections, Lighting.DescendantAdded:Connect(function(desc)
    if not Running then return end
    hookLightingEffectGuard(desc)
    if cfg.Fullbright then
        enforceFullbrightNow()
    end
    if cfg.RemoveFog then
        enforceRemoveFogNow()
    end
end))

-- Vòng kiểm tra định kỳ mỗi 0.35s đề phòng game Tween mượt thông số thời tiết mà không bắn sự kiện rõ
task.spawn(function()
    while Running do
        if cfg.Fullbright then
            enforceFullbrightNow()
        end
        if cfg.RemoveFog then
            enforceRemoveFogNow()
        end
        task.wait(0.35)
    end
end)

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

-- // HỖ TRỢ LẤY PART TRUNG TÂM //
local function getTargetPart(obj)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj end
    if obj:IsA("Model") or obj:IsA("Tool") then
        local hrp = obj:FindFirstChild("HumanoidRootPart")
        if hrp and hrp:IsA("BasePart") then return hrp end
        local head = obj:FindFirstChild("Head")
        if head and head:IsA("BasePart") then return head end
        local mainPart = obj:FindFirstChild("MainPart")
        if mainPart and mainPart:IsA("BasePart") then return mainPart end
        if obj.PrimaryPart then return obj.PrimaryPart end
        local handle = obj:FindFirstChild("Handle") or obj:FindFirstChild("FakeHandle")
        if handle and handle:IsA("BasePart") then return handle end
        return obj:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function isPlayerOrSurvivor(obj)
    if not obj or not obj:IsA("Model") or obj == LocalPlayer.Character then return false end
    if Players:GetPlayerFromCharacter(obj) ~= nil then
        return true
    end
    if obj:GetAttribute("Player") == true then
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
    if isPlayerOrSurvivor(obj) then return false end
    local hum = obj:FindFirstChildOfClass("Humanoid")
    local root = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj.PrimaryPart
    if not hum or hum.Health <= 0 or not root then return false end
    return true, hum, root
end

-- ============================================================================
-- HỆ THỐNG ESP TOÀN BẢN ĐỒ
-- ============================================================================
local ESPHolderFolder = Instance.new("Folder")
ESPHolderFolder.Name = "SAR_ESP_System"
ESPHolderFolder.Parent = workspace

local ESPRegistry = {}

local function destroyESPEntry(obj)
    local rec = ESPRegistry[obj]
    if not rec then return end
    if rec.Billboard and rec.Billboard.Parent then
        pcall(function() rec.Billboard:Destroy() end)
    end
    if rec.Highlight and rec.Highlight.Parent then
        pcall(function() rec.Highlight:Destroy() end)
    end
    ESPRegistry[obj] = nil
end

local function clearAllESP()
    for obj in pairs(ESPRegistry) do
        destroyESPEntry(obj)
    end
end

local function createBillboardForObject(adorneePart, color, displayText)
    local bb = Instance.new("BillboardGui")
    bb.Name = "SAR_ESP_Tag"
    bb.Adornee = adorneePart
    bb.Size = UDim2.new(0, 220, 0, 38)
    bb.StudsOffset = Vector3.new(0, 2.2, 0)
    bb.AlwaysOnTop = true
    bb.LightInfluence = 0
    bb.MaxDistance = cfg.ESPMaxDistance or 2500
    bb.Enabled = true
    bb.Parent = ESPHolderFolder

    local lbl = Instance.new("TextLabel")
    lbl.Name = "InfoLabel"
    lbl.Size = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = displayText
    lbl.TextColor3 = color
    lbl.TextStrokeColor3 = Color3.fromRGB(5, 8, 18)
    lbl.TextStrokeTransparency = 0.15
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 13
    lbl.Parent = bb

    return bb, lbl
end

local function registerESPTarget(obj, kind, category, color, displayName)
    if not obj or not obj.Parent or obj == LocalPlayer.Character then return end
    if ESPRegistry[obj] then
        ESPRegistry[obj].Category = category
        ESPRegistry[obj].Color = color
        ESPRegistry[obj].DisplayName = displayName
        return
    end

    local part = getTargetPart(obj)
    if not part then return end

    local bb, lbl = createBillboardForObject(part, color, displayName)
    ESPRegistry[obj] = {
        Target = obj,
        Adornee = part,
        Kind = kind,
        Category = category,
        Color = color,
        DisplayName = displayName,
        Billboard = bb,
        TitleLbl = lbl,
        Highlight = nil,
    }
end

local function scanAndRegisterStructure(inst)
    if not inst or not inst.Parent then return end
    if inst:IsDescendantOf(ESPHolderFolder) or inst:IsDescendantOf(ZoneVisualsFolder) then return end
    if DroppedItemsFolder and inst:IsDescendantOf(DroppedItemsFolder) then return end
    if CharactersFolder and inst:IsDescendantOf(CharactersFolder) then return end

    if inst:IsA("Model") then
        local lower = string.lower(inst.Name)
        local isCrate = inst:GetAttribute("Crate") == true or string.find(lower, "crate", 1, true) or string.find(lower, "airdrop", 1, true) or string.find(lower, "supply", 1, true) or string.find(lower, "dropped bag", 1, true)
        local isStructure = isCrate
            or string.find(lower, "generator", 1, true)
            or string.find(lower, "turret", 1, true)
            or string.find(lower, "workbench", 1, true)
            or string.find(lower, "shredder", 1, true)
            or string.find(lower, "recycler", 1, true)
            or string.find(lower, "gas pump", 1, true)
            or string.find(lower, "fuel pump", 1, true)

        if isStructure then
            local label = inst.Name
            if inst:GetAttribute("Crate") == true then
                local rarity = inst:GetAttribute("Rarity")
                label = "Crate" .. (rarity and (" [" .. tostring(rarity) .. "]") or "")
            end
            registerESPTarget(inst, "Structure", "Structures", ESP_COLORS.Structures, label)
        end
    end
end

local function registerAllExistingWorldEntities()
    DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")
    CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")

    if DroppedItemsFolder then
        for _, item in ipairs(DroppedItemsFolder:GetChildren()) do
            local cat, col = classifyDetailedItem(item)
            registerESPTarget(item, "Item", cat, col, item.Name)
        end
    end

    local charContainer = CharactersFolder or workspace
    for _, model in ipairs(charContainer:GetChildren()) do
        if model:IsA("Model") and model ~= LocalPlayer.Character then
            local hum = model:FindFirstChildOfClass("Humanoid")
            if hum and hum.Health > 0 then
                if isPlayerOrSurvivor(model) then
                    registerESPTarget(model, "Mob", "Player", ESP_COLORS.Player, model.Name)
                else
                    registerESPTarget(model, "Mob", "Zombie", ESP_COLORS.Zombie, model.Name)
                end
            end
        end
    end

    local mapFolder = workspace:FindFirstChild("Map")
    if mapFolder then
        local crates = mapFolder:FindFirstChild("Crates")
        if crates then
            for _, cr in ipairs(crates:GetChildren()) do
                scanAndRegisterStructure(cr)
            end
        end
        for _, desc in ipairs(mapFolder:GetDescendants()) do
            if desc:IsA("Model") then
                scanAndRegisterStructure(desc)
            end
        end
    end
    for _, topObj in ipairs(workspace:GetChildren()) do
        if topObj:IsA("Model") and topObj ~= LocalPlayer.Character then
            scanAndRegisterStructure(topObj)
        end
    end
end

local MAX_ACTIVE_HIGHLIGHTS = 45

local function updateESPVisuals()
    if not cfg.ESPEnabled then
        for _, rec in pairs(ESPRegistry) do
            if rec.Billboard then rec.Billboard.Enabled = false end
            if rec.Highlight then rec.Highlight.Enabled = false end
        end
        return
    end

    local _, myHRP = getCharacter()
    local maxDist = math.max(50, tonumber(cfg.ESPMaxDistance) or 2500)
    local highlightList = {}

    for obj, rec in pairs(ESPRegistry) do
        if not obj or not obj.Parent or not rec.Adornee or not rec.Adornee.Parent then
            destroyESPEntry(obj)
        else
            local catEnabled = (cfg.ESPCategories[rec.Category] == true)
            if not catEnabled then
                if rec.Billboard then rec.Billboard.Enabled = false end
                if rec.Highlight then rec.Highlight.Enabled = false end
            else
                local hum = nil
                if rec.Kind == "Mob" then
                    hum = obj:FindFirstChildOfClass("Humanoid")
                    if not hum or hum.Health <= 0 then
                        destroyESPEntry(obj)
                        continue
                    end
                end

                local dist = myHRP and (myHRP.Position - rec.Adornee.Position).Magnitude or 0
                if dist > maxDist then
                    if rec.Billboard then rec.Billboard.Enabled = false end
                    if rec.Highlight then rec.Highlight.Enabled = false end
                else
                    if rec.Billboard then
                        rec.Billboard.MaxDistance = maxDist
                        local showAnyText = cfg.ESPShowLabels or cfg.ESPShowDistance or (rec.Kind == "Mob" and cfg.ESPShowHealth)
                        rec.Billboard.Enabled = showAnyText

                        if showAnyText and rec.TitleLbl then
                            rec.TitleLbl.TextColor3 = rec.Color
                            local parts = {}
                            if cfg.ESPShowLabels then
                                table.insert(parts, rec.DisplayName)
                            end
                            if cfg.ESPShowDistance then
                                table.insert(parts, string.format("[%dm]", math.floor(dist + 0.5)))
                            end
                            local line1 = table.concat(parts, " ")
                            if rec.Kind == "Mob" and cfg.ESPShowHealth and hum then
                                local hpStr = string.format("HP: %d/%d", math.floor(hum.Health + 0.5), math.floor(hum.MaxHealth + 0.5))
                                rec.TitleLbl.Text = (line1 ~= "" and (line1 .. "\n" .. hpStr) or hpStr)
                            else
                                rec.TitleLbl.Text = line1
                            end
                        end
                    end

                    if cfg.ESPShowChams then
                        table.insert(highlightList, { Rec = rec, Dist = dist })
                    elseif rec.Highlight then
                        rec.Highlight.Enabled = false
                    end
                end
            end
        end
    end

    if cfg.ESPShowChams then
        table.sort(highlightList, function(a, b) return a.Dist < b.Dist end)
        for idx, item in ipairs(highlightList) do
            local rec = item.Rec
            if idx <= MAX_ACTIVE_HIGHLIGHTS then
                if not rec.Highlight or not rec.Highlight.Parent then
                    local hl = Instance.new("Highlight")
                    hl.Name = "SAR_ESP_Charm"
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Parent = ESPHolderFolder
                    rec.Highlight = hl
                end
                rec.Highlight.Adornee = rec.Target
                rec.Highlight.FillColor = rec.Color
                rec.Highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
                rec.Highlight.FillTransparency = 0.35
                rec.Highlight.OutlineTransparency = 0.05
                rec.Highlight.Enabled = true
            elseif rec.Highlight then
                rec.Highlight.Enabled = false
            end
        end
    end
end

local function hookInstantESPListeners()
    DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")
    CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")

    if DroppedItemsFolder then
        table.insert(Connections, DroppedItemsFolder.ChildAdded:Connect(function(child)
            if not Running then return end
            task.defer(function()
                if Running and child and child.Parent then
                    local cat, col = classifyDetailedItem(child)
                    registerESPTarget(child, "Item", cat, col, child.Name)
                    if cfg.ESPEnabled then pcall(updateESPVisuals) end
                end
            end)
        end))
        table.insert(Connections, DroppedItemsFolder.ChildRemoved:Connect(function(child)
            destroyESPEntry(child)
        end))
    end

    if CharactersFolder then
        table.insert(Connections, CharactersFolder.ChildAdded:Connect(function(child)
            if not Running then return end
            task.defer(function()
                if Running and child and child.Parent and child:IsA("Model") and child ~= LocalPlayer.Character then
                    local hum = child:WaitForChild("Humanoid", 3)
                    if Running and child.Parent and hum and hum.Health > 0 then
                        if isPlayerOrSurvivor(child) then
                            registerESPTarget(child, "Mob", "Player", ESP_COLORS.Player, child.Name)
                        else
                            registerESPTarget(child, "Mob", "Zombie", ESP_COLORS.Zombie, child.Name)
                        end
                        if cfg.ESPEnabled then pcall(updateESPVisuals) end
                    end
                end
            end)
        end))
        table.insert(Connections, CharactersFolder.ChildRemoved:Connect(function(child)
            destroyESPEntry(child)
        end))
    end

    table.insert(Connections, workspace.ChildAdded:Connect(function(child)
        if not Running then return end
        task.defer(function()
            if Running and child and child.Parent then
                scanAndRegisterStructure(child)
            end
        end)
    end))
    table.insert(Connections, workspace.ChildRemoved:Connect(function(child)
        destroyESPEntry(child)
    end))
end

registerAllExistingWorldEntities()
hookInstantESPListeners()

-- // MOVEMENT (SPEED HACK LOCK + PULSE SPEED BOOST LIÊN KẾT) //
local savedCanCollide = {}
local flyBodyVel, flyBodyGyro
local speedWasControlled = false
local capturedBaseWalkSpeed = nil
local DEFAULT_GAME_WALKSPEED = 16

local pulseCycleStart = 0
local pulseIsBoosting = false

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

local function restoreDefaultGameSpeed()
    local _, _, hum = getCharacter()
    local targetBase = capturedBaseWalkSpeed or DEFAULT_GAME_WALKSPEED
    if targetBase > 24 then
        targetBase = DEFAULT_GAME_WALKSPEED
    end
    if hum and hum.Parent then
        pcall(function()
            hum.WalkSpeed = targetBase
        end)
    end
    speedWasControlled = false
    capturedBaseWalkSpeed = nil
    pulseIsBoosting = false
end

local function resetMovementDefaults()
    stopFly()
    restoreNoClip()
    restoreDefaultGameSpeed()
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
-- GIAO DIỆN GALAXY DARK (580 x 540, NÚT & CHỮ SÁNG MÀU BLUE)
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

local MainFrame = Instance.new("Frame")
MainFrame.Name = "GalaxyMain"
MainFrame.Size = UDim2.new(0, 740, 0, 580)
MainFrame.Position = UDim2.new(0, 24, 0.5, -290)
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
Title.Text = "SAR HUB v53  |  GALAXY DARK EDITION"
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
    btn.Size = UDim2.new(1/7, -5.2, 1, 0)
    btn.BackgroundColor3 = Color3.fromRGB(17, 34, 68)
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(125, 211, 252)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.Parent = TabBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
    local st = Instance.new("UIStroke")
    st.Color = Color3.fromRGB(56, 189, 248)
    st.Thickness = 1
    st.Parent = btn
    return btn
end

local LootTabBtn     = makeTabBtn("1. Auto Loot")
local AuraTabBtn     = makeTabBtn("2. Kill Aura")
local ShotAuraTabBtn = makeTabBtn("3. Shot Aura")
local ESPTabBtn      = makeTabBtn("4. ESP")
local FunTabBtn      = makeTabBtn("5. Fun")
local PlayerTabBtn   = makeTabBtn("6. Player")
local MiscTabBtn     = makeTabBtn("7. Misc")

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
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 7)
    layout.Parent = page
    return page
end

local LootPage     = makePage()
local AuraPage     = makePage()
local ShotAuraPage = makePage()
local ESPPage      = makePage()
local FunPage      = makePage()
local PlayerPage   = makePage()
local MiscPage     = makePage()

AuraPage.Visible = false
ShotAuraPage.Visible = false
ESPPage.Visible = false
FunPage.Visible = false
PlayerPage.Visible = false
MiscPage.Visible = false

local tabMap = {
    Loot     = { Page = LootPage,     Btn = LootTabBtn },
    Aura     = { Page = AuraPage,     Btn = AuraTabBtn },
    ShotAura = { Page = ShotAuraPage, Btn = ShotAuraTabBtn },
    ESP      = { Page = ESPPage,      Btn = ESPTabBtn },
    Fun      = { Page = FunPage,      Btn = FunTabBtn },
    Player   = { Page = PlayerPage,   Btn = PlayerTabBtn },
    Misc     = { Page = MiscPage,     Btn = MiscTabBtn },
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
ShotAuraTabBtn.MouseButton1Click:Connect(function() setActiveTab("ShotAura") end)
ESPTabBtn.MouseButton1Click:Connect(function() setActiveTab("ESP") end)
FunTabBtn.MouseButton1Click:Connect(function() setActiveTab("Fun") end)
PlayerTabBtn.MouseButton1Click:Connect(function() setActiveTab("Player") end)
MiscTabBtn.MouseButton1Click:Connect(function() setActiveTab("Misc") end)

local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    TabBar.Visible = not minimized
    for k, item in pairs(tabMap) do
        item.Page.Visible = (not minimized) and (k == activeTab)
    end
    MainFrame.Size = minimized and UDim2.new(0, 740, 0, 44) or UDim2.new(0, 740, 0, 580)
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

local function addStepper(parent, label, configKey, minVal, maxVal, step, suffix, onChanged)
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
        if onChanged then onChanged(cfg[configKey]) end
        requestAutoSave()
    end)
    plus.MouseButton1Click:Connect(function()
        cfg[configKey] = math.min(maxVal, math.floor((cfg[configKey] + step) * 100 + 0.5) / 100)
        refresh()
        if onChanged then onChanged(cfg[configKey]) end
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
-- NỘI DUNG TỪNG TAB
-- ============================================================================

-- // TAB 1: AUTO LOOT //
addSectionHeader(LootPage, "AUTO LOOT (ĐÃ MỞ FUEL - BỎ KIỂM TRA BALO & 10X - GIỮ ZONE)")
bindConfigToggle(LootPage, "Loot Item (On/Off)", "LootEnabled")
bindConfigToggle(LootPage, "Loot tất cả item (All Items - Bao gồm Fuel)", "LootAll")
bindConfigToggle(LootPage, "Loot theo mục đã chọn (Selected Categories)", "LootByCategory")
addStepper(LootPage, "Phạm vi nhặt", "PickupRadius", 6, 150, 4, " st")
addStepper(LootPage, "Độ trễ nhặt", "PickupDelay", 0.02, 1.0, 0.02, "s")

addSectionHeader(LootPage, "DANH SÁCH MỤC LỌC CHUẨN WIKI (CHỌN MỤC NÀO CHỈ LOOT ĐÚNG ITEM MỤC ĐÓ)")
local lootCatDefs = {
    { key = "Medicals",       label = "Medkit & Hồi máu (Medkit, Advanced Medkit, Bandage)" },
    { key = "Compounds",      label = "Compounds (Compound R, Compound I, Compound S, Recovery)" },
    { key = "Foods",          label = "Foods (Carrot, Golden Carrot, Bloxy Cola, Bloxiade, Chips, Beans, MRE)" },
    { key = "Fuels",          label = "Fuels (Fuel, Refined Fuel, Nuclear Fuel - Cơ chế AdjustBackpack)" },
    { key = "Scrap",          label = "Scrap (Screws, Scrap, Tray, Spatula, Refined Metal, Watch, TV, AC...)" },
    { key = "Batteries",      label = "Batteries (Battery, Battery Pack, Power Cell...)" },
    { key = "AlienMaterials", label = "Alien Materials (Yellow/Blue/Green/Purple/Orange Crystal, Alien Component)" },
    { key = "Ammo",           label = "Ammo (Pistol, Medium, Long, Shells, Ammo Box)" },
    { key = "Guns",           label = "Guns (Pistol, AK-47, Shotgun, Sniper, AA-12, LMG, Ray Gun, Flamethrower...)" },
    { key = "Melees",         label = "Melees (Bat, Knife, Crowbar, Katana, Fire Axe, Chainsaw, Energy Blade...)" },
    { key = "Throwables",     label = "Throwables (Grenade, Molotov, Tear Gas, Flashbang, Pipe Bomb, C4, Potions)" },
    { key = "Armor",          label = "Armor & Wearables (Light/Medium/Heavy/Power Armor, Gas Mask, Birthday Hat)" },
    { key = "Backpacks",      label = "Backpacks (Basic/Default Backpack, Good Backpack, Great Backpack)" },
    { key = "Tools",          label = "Tools (Repair Hammer, Upgrade Hammer, Wrench, Military Keycard...)" },
    { key = "Blueprints",     label = "Blueprints (Barbed Wire, Landmine, Electric Fence, Bear Trap...)" },
}

for _, info in ipairs(lootCatDefs) do
    local cKey = info.key
    addToggle(
        LootPage,
        info.label,
        function() return cfg.LootCategories[cKey] end,
        function(v) cfg.LootCategories[cKey] = v end,
        LOOT_COLORS[cKey]
    )
end

addSectionHeader(LootPage, "CHẾ ĐỘ DƯỚI CÙNG AUTO LOOT")
bindConfigToggle(LootPage, "mode (Không cần Backpack - Chỉ áp dụng Loot tất cả item)", "NoBackpackMode")

-- // TAB 2: KILL AURA (CHỈ CẬN CHIẾN) //
addSectionHeader(AuraPage, "KILL AURA (VŨ KHÍ CẬN CHIẾN)")
bindConfigToggle(AuraPage, "Bật Kill Aura", "KillAura")
bindConfigToggle(AuraPage, "Vung vũ khí nhanh (Fast Swing - Giảm hồi chiêu & tua animation)", "FastSwing", function(state)
    if not state and typeof(getgenv().SAR_RestoreSwingStats) == "function" then
        pcall(getgenv().SAR_RestoreSwingStats)
    end
end)
addStepper(AuraPage, "Mức tăng tốc vung cận chiến (%)", "SwingSpeedBonus", 10, 85, 5, "%")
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

-- // TAB 3: SHOT AURA (TẤT CẢ CHỨC NĂNG BẮN SÚNG, PHẠM VI BẮN & NÉ ZOMBIE) //
addSectionHeader(ShotAuraPage, "1. BẮN TỰ ĐỘNG & PHẠM VI (SHOT AURA + AIM)")
bindConfigToggle(ShotAuraPage, "Bật ShotAura + Ai (Tự ngắm đầu zombie / thân quái mới chui lên)", "ShotAuraAiEnabled", function(state)
    if not state then
        local _, hrp, hum = getCharacter()
        if hum and hrp and hum.Parent and not cfg.ShotFollowEnabled then
            pcall(function() hum:MoveTo(hrp.Position) end)
        end
    end
end)
addStepper(ShotAuraPage, "Phạm vi bắn (Shot Range)", "ShotAuraRange", 20, 500, 10, " st")
bindConfigToggle(ShotAuraPage, "Dừng lại để bắn zombie (Tăng chuẩn xác, hết quái mới đi tiếp)", "ShotStopToShoot")

addSectionHeader(ShotAuraPage, "2. AI NÉ ZOMBIE KHI BẮN")
bindConfigToggle(ShotAuraPage, "Né zombie chủ động (Lùi & lách ngang khi bị áp sát)", "ShotEvadeEnabled")
addStepper(ShotAuraPage, "Tầm cảnh báo né zombie (Evade Radius)", "ShotEvadeRadius", 6, 40, 2, " st")
bindConfigToggle(ShotAuraPage, "Spam nhảy liên tục khi né zombie áp sát (Chạm đất nhảy)", "ShotSpamJump")

-- // TAB 3: ESP TOÀN DIỆN //
addSectionHeader(ESPPage, "1. CÀI ĐẶT CHUNG ESP (HIỂN THỊ TỨC THÌ TOÀN BẢN ĐỒ)")
bindConfigToggle(ESPPage, "Bật ESP Master (On/Off)", "ESPEnabled", function()
    pcall(updateESPVisuals)
end)
addStepper(ESPPage, "Phạm vi quét ESP (Max Distance)", "ESPMaxDistance", 100, 5000, 100, " st", function()
    pcall(updateESPVisuals)
end)
bindConfigToggle(ESPPage, "Hiển thị Tên mục tiêu (Show Labels)", "ESPShowLabels", function()
    pcall(updateESPVisuals)
end)
bindConfigToggle(ESPPage, "Hiển thị Khoảng cách (Show Distance)", "ESPShowDistance", function()
    pcall(updateESPVisuals)
end)
bindConfigToggle(ESPPage, "Hiển thị Thanh/Số Máu Mob & Player (Show Health)", "ESPShowHealth", function()
    pcall(updateESPVisuals)
end)
bindConfigToggle(ESPPage, "Charm màu đậm xuyên tường (Highlight Chams)", "ESPShowChams", function()
    pcall(updateESPVisuals)
end)

addButton(ESPPage, "Bật / Tắt nhanh toàn bộ danh mục ESP bên dưới", function()
    local anyOff = false
    for _, v in pairs(cfg.ESPCategories) do
        if not v then anyOff = true break end
    end
    for k in pairs(cfg.ESPCategories) do
        cfg.ESPCategories[k] = anyOff
    end
    refreshAllUI()
    pcall(updateESPVisuals)
    requestAutoSave()
end)

addSectionHeader(ESPPage, "2. THỰC THỂ SỐNG (ZOMBIE & PLAYER / SURVIVORS)")
local espEntityDefs = {
    { key = "Zombie", label = "Zombie / Mob ESP (Đỏ đậm)" },
    { key = "Player", label = "Player / Survivors ESP (Xanh nước biển đậm)" },
}
for _, info in ipairs(espEntityDefs) do
    local k = info.key
    addToggle(
        ESPPage,
        info.label,
        function() return cfg.ESPCategories[k] end,
        function(v)
            cfg.ESPCategories[k] = v
            pcall(updateESPVisuals)
        end,
        ESP_COLORS[k]
    )
end

addSectionHeader(ESPPage, "3. VẬT PHẨM & CÔNG TRÌNH (ITEM & STRUCTURES ESP)")
local espItemDefs = {
    { key = "Fuel",       label = "Fuel ESP (Xăng / Refined Fuel)" },
    { key = "Gun",        label = "Gun ESP (Súng)" },
    { key = "Melee",      label = "Melee & Throwable ESP (Cận chiến & Tear Gas/Grenade)" },
    { key = "Medical",    label = "Medical ESP (Medkit, Bandage, Compounds)" },
    { key = "Armor",      label = "Armor ESP (Giáp Light / Medium / Heavy)" },
    { key = "Food",       label = "Food ESP (Đồ ăn & Nước uống)" },
    { key = "Scrap",      label = "Scrap ESP (Phế liệu & Tài nguyên)" },
    { key = "Batteries",  label = "Batteries ESP (Pin & Battery Pack)" },
    { key = "Ammo",       label = "Ammo ESP (Đạn các loại & Ammo Box)" },
    { key = "Blueprints", label = "Blueprints ESP (Bản vẽ & Bẫy/Công trình)" },
    { key = "Utilities",  label = "Utilities ESP (Gas Mask, Backpack, Phụ kiện xe)" },
    { key = "Structures", label = "Structures ESP (Rương Crates, Thính, Túi đồ chết)" },
}

for _, info in ipairs(espItemDefs) do
    local k = info.key
    addToggle(
        ESPPage,
        info.label,
        function() return cfg.ESPCategories[k] end,
        function(v)
            cfg.ESPCategories[k] = v
            pcall(updateESPVisuals)
        end,
        ESP_COLORS[k]
    )
end

-- // TAB 4: PLAYER (SPEED HACK LOCK + PULSE SPEED BOOST LIÊN KẾT) //
addSectionHeader(PlayerPage, "SPEED HACK (LOCK TỐC ĐỘ CỐ ĐỊNH - KẾT HỢP ĐƯỢC VỚI SPEED BOOST)")
bindConfigToggle(PlayerPage, "Speed Hack (Lock WalkSpeed)", "SpeedHack", function(state)
    if not state and not cfg.PulseSpeed then
        restoreDefaultGameSpeed()
    end
end)
addStepper(PlayerPage, "Walk Speed (Mức Lock)", "WalkSpeed", 10, 120, 2, " st/s")

addSectionHeader(PlayerPage, "SPEED BOOST / PULSE SPEED (TĂNG TẠM THỜI RỒI VỀ SPEED LOCK HOẶC MẶC ĐỊNH)")
bindConfigToggle(PlayerPage, "Speed Boost (Tăng tạm thời theo nhịp)", "PulseSpeed", function(state)
    if state then
        pulseCycleStart = os.clock()
        pulseIsBoosting = true
    else
        pulseIsBoosting = false
        if not cfg.SpeedHack then
            restoreDefaultGameSpeed()
        end
    end
end)
addStepper(PlayerPage, "Boost Speed (Tốc độ tăng tạm thời)", "PulseWalkSpeed", 16, 120, 2, " st/s")
addStepper(PlayerPage, "Thời gian Boost (Active Time)", "PulseActiveTime", 0.5, 5.0, 0.25, "s")
addStepper(PlayerPage, "Thời gian nghỉ (Rest Time)", "PulseRestTime", 0.5, 6.0, 0.5, "s")

addSectionHeader(PlayerPage, "FAST RELOAD (RÚT NGẮN THỜI GIAN THAY ĐẠN SÚNG)")
bindConfigToggle(PlayerPage, "Bật Fast Reload (Giảm thời gian nạp đạn)", "FastReload", function(state)
    if not state and typeof(getgenv().SAR_RestoreReloadStats) == "function" then
        pcall(getgenv().SAR_RestoreReloadStats)
    end
end)
addStepper(PlayerPage, "Mức rút ngắn thời gian nạp (%)", "ReloadSpeedBonus", 10, 85, 5, "%")

addSectionHeader(PlayerPage, "DI CHUYỂN KHÁC")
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

addSectionHeader(PlayerPage, "ĐI THEO NGƯỜI CHƠI TRONG SERVER (FOLLOW PLAYER)")

local selectedFollowPlayerName = nil
local rebuildShotFollowPlayersUI = nil

bindConfigToggle(PlayerPage, "Bật đi theo sau người chơi (Khi vượt mốc khoảng cách)", "ShotFollowEnabled", function(state)
    if not state then
        local _, hrp, hum = getCharacter()
        if hum and hrp and hum.Parent and not cfg.ShotAuraAiEnabled then
            pcall(function() hum:MoveTo(hrp.Position) end)
        end
    end
end)

addStepper(PlayerPage, "Khoảng cách bám theo người chơi", "ShotFollowDistance", 5, 150, 5, " st")

addButton(PlayerPage, "Reset Players (Quét lại người chơi trong server)", function(btn)
    if typeof(rebuildShotFollowPlayersUI) == "function" then
        rebuildShotFollowPlayersUI()
    end
    btn.Text = "Đã cập nhật danh sách người chơi!"
    task.delay(1.2, function()
        if btn and btn.Parent then
            btn.Text = "Reset Players (Quét lại người chơi trong server)"
        end
    end)
end)

local shotPlayerFrame = Instance.new("Frame")
shotPlayerFrame.Size = UDim2.new(1, -8, 0, 108)
shotPlayerFrame.BackgroundColor3 = Color3.fromRGB(12, 20, 44)
shotPlayerFrame.Parent = PlayerPage
Instance.new("UICorner", shotPlayerFrame).CornerRadius = UDim.new(0, 8)
local spStroke = Instance.new("UIStroke")
spStroke.Color = Color3.fromRGB(56, 189, 248)
spStroke.Thickness = 1
spStroke.Parent = shotPlayerFrame

local shotPlayerScroll = Instance.new("ScrollingFrame")
shotPlayerScroll.Size = UDim2.new(1, -10, 1, -10)
shotPlayerScroll.Position = UDim2.new(0, 5, 0, 5)
shotPlayerScroll.BackgroundTransparency = 1
shotPlayerScroll.ScrollBarThickness = 4
shotPlayerScroll.ScrollBarImageColor3 = Color3.fromRGB(56, 189, 248)
shotPlayerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
shotPlayerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
shotPlayerScroll.Parent = shotPlayerFrame

local shotPlayerLayout = Instance.new("UIListLayout")
shotPlayerLayout.Padding = UDim.new(0, 4)
shotPlayerLayout.Parent = shotPlayerScroll

rebuildShotFollowPlayersUI = function()
    for _, ch in ipairs(shotPlayerScroll:GetChildren()) do
        if ch:IsA("TextButton") then
            ch:Destroy()
        end
    end

    local foundAny = false
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            foundAny = true
            local isSel = (selectedFollowPlayerName == plr.Name)
            local pBtn = Instance.new("TextButton")
            pBtn.Size = UDim2.new(1, -4, 0, 26)
            pBtn.BackgroundColor3 = isSel and Color3.fromRGB(37, 99, 235) or Color3.fromRGB(20, 36, 72)
            pBtn.Text = (isSel and "✓ Đang đi theo: " or "Chọn đi theo: ") .. plr.DisplayName .. " (@" .. plr.Name .. ")"
            pBtn.TextColor3 = Color3.fromRGB(240, 249, 255)
            pBtn.Font = Enum.Font.GothamBold
            pBtn.TextSize = 11
            pBtn.Parent = shotPlayerScroll
            Instance.new("UICorner", pBtn).CornerRadius = UDim.new(0, 6)

            pBtn.MouseButton1Click:Connect(function()
                selectedFollowPlayerName = plr.Name
                rebuildShotFollowPlayersUI()
            end)
        end
    end

    if not foundAny then
        local noPlrBtn = Instance.new("TextButton")
        noPlrBtn.Size = UDim2.new(1, -4, 0, 26)
        noPlrBtn.BackgroundColor3 = Color3.fromRGB(20, 36, 72)
        noPlrBtn.Text = "Chưa có người chơi khác trong server — bấm Reset Players"
        noPlrBtn.TextColor3 = Color3.fromRGB(186, 230, 253)
        noPlrBtn.Font = Enum.Font.GothamSemibold
        noPlrBtn.TextSize = 11
        noPlrBtn.Parent = shotPlayerScroll
        Instance.new("UICorner", noPlrBtn).CornerRadius = UDim.new(0, 6)
    end
end
rebuildShotFollowPlayersUI()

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
    BlacklistedEquipInstances = setmetatable({}, { __mode = "k" })
    resetMovementDefaults()
    applyFullbright(false)
    applyRemoveFog(false)
    pcall(updateESPVisuals)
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

-- // TAB 5: FUN (TẠO PART SPEED + KHỐI TẠO NHANH + 3 TẤM KÍNH + ẨN + DANH SÁCH LƯU) //
addSectionHeader(FunPage, "1. TẠO PART SPEED (PHÍM Q BẬT/TẮT | PHÍM R XOAY | MẶC ĐỊNH 20.0 ST)")

local FunMod = {
    CanCreatePart = true,
    CreateModeActive = false,
    RotateStepDeg = 90,
    YawDeg = 0,
    DefaultPartLength = 20.0,
    QuickPartLength = 30.0,
    PartThickness = 0.40,
    PartWidth = 10.0,
    WallHeight = 6.0,
    PartSpeed = 100,
    AddGlassEnclosure = true,
    AutoSnapJoints = true,
    HideAll = false,
    SelectedId = nil,
    Items = {},
    NextIndex = 1,
    Folder = nil,
    Mouse = nil,
    GhostPart = nil,
    GhostHead = nil,
    GhostTail = nil,
    StatusLbl = nil,
    ToggleCanCreateBtn = nil,
    QuickKeyQBtn = nil,
    RotateRBtn = nil,
    QuickSpawnBtn = nil,
    QuickLenValLbl = nil,
    QMinusBtn = nil,
    QPlusBtn = nil,
    GlassToggleBtn = nil,
    HideAllFunBtn = nil,
    ClearAllFunBtn = nil,
    SavedScroll = nil,
    SyncThick = nil,
    SyncWidth = nil,
    SyncHeight = nil,
    SyncSpeed = nil,
}

local funUIOk, funUIError = pcall(function()
    local sLbl = Instance.new("TextLabel")
    sLbl.Size = UDim2.new(1, -8, 0, 32)
    sLbl.BackgroundColor3 = Color3.fromRGB(14, 24, 52)
    sLbl.Text = "Phím Q: Bật/tắt chế độ tạo Part (mặc định dài 20.0 st) | Phím R: Xoay hướng"
    sLbl.TextColor3 = Color3.fromRGB(186, 230, 253)
    sLbl.Font = Enum.Font.GothamSemibold
    sLbl.TextSize = 11
    sLbl.TextWrapped = true
    sLbl.Parent = FunPage
    Instance.new("UICorner", sLbl).CornerRadius = UDim.new(0, 8)
    do
        local st = Instance.new("UIStroke")
        st.Color = Color3.fromRGB(30, 80, 130)
        st.Thickness = 1
        st.Parent = sLbl
    end
    FunMod.StatusLbl = sLbl

    local cCard = Instance.new("Frame")
    cCard.Size = UDim2.new(1, -8, 0, 74)
    cCard.BackgroundColor3 = Color3.fromRGB(14, 24, 52)
    cCard.Parent = FunPage
    Instance.new("UICorner", cCard).CornerRadius = UDim.new(0, 8)
    do
        local st = Instance.new("UIStroke")
        st.Color = Color3.fromRGB(30, 80, 130)
        st.Thickness = 1
        st.Parent = cCard
    end

    local bCan = Instance.new("TextButton")
    bCan.Size = UDim2.new(0.48, -10, 0, 30)
    bCan.Position = UDim2.new(0, 8, 0, 6)
    bCan.BackgroundColor3 = Color3.fromRGB(22, 163, 74)
    bCan.Text = "Tạo Part: ON"
    bCan.TextColor3 = Color3.fromRGB(255, 255, 255)
    bCan.Font = Enum.Font.GothamBold
    bCan.TextSize = 11
    bCan.Parent = cCard
    Instance.new("UICorner", bCan).CornerRadius = UDim.new(0, 6)
    FunMod.ToggleCanCreateBtn = bCan

    local bQ = Instance.new("TextButton")
    bQ.Size = UDim2.new(0.52, -8, 0, 30)
    bQ.Position = UDim2.new(0.48, 2, 0, 6)
    bQ.BackgroundColor3 = Color3.fromRGB(2, 132, 199)
    bQ.Text = "Chế độ tạo [Q]: TẮT"
    bQ.TextColor3 = Color3.fromRGB(255, 255, 255)
    bQ.Font = Enum.Font.GothamBold
    bQ.TextSize = 11
    bQ.Parent = cCard
    Instance.new("UICorner", bQ).CornerRadius = UDim.new(0, 6)
    FunMod.QuickKeyQBtn = bQ

    local bR = Instance.new("TextButton")
    bR.Size = UDim2.new(1, -16, 0, 28)
    bR.Position = UDim2.new(0, 8, 0, 40)
    bR.BackgroundColor3 = Color3.fromRGB(29, 78, 216)
    bR.Text = "Xoay góc [R]: 0°  |  Mặc định dài cố định: 20.0 st"
    bR.TextColor3 = Color3.fromRGB(255, 255, 255)
    bR.Font = Enum.Font.GothamBold
    bR.TextSize = 11
    bR.Parent = cCard
    Instance.new("UICorner", bR).CornerRadius = UDim.new(0, 6)
    FunMod.RotateRBtn = bR

    local qCard = Instance.new("Frame")
    qCard.Size = UDim2.new(1, -8, 0, 74)
    qCard.BackgroundColor3 = Color3.fromRGB(14, 24, 52)
    qCard.Parent = FunPage
    Instance.new("UICorner", qCard).CornerRadius = UDim.new(0, 8)
    do
        local st = Instance.new("UIStroke")
        st.Color = Color3.fromRGB(30, 80, 130)
        st.Thickness = 1
        st.Parent = qCard
    end

    local bQuick = Instance.new("TextButton")
    bQuick.Size = UDim2.new(0.42, -10, 0, 30)
    bQuick.Position = UDim2.new(0, 8, 0, 6)
    bQuick.BackgroundColor3 = Color3.fromRGB(29, 78, 216)
    bQuick.Text = "+ Tạo nhanh Part"
    bQuick.TextColor3 = Color3.fromRGB(255, 255, 255)
    bQuick.Font = Enum.Font.GothamBold
    bQuick.TextSize = 11
    bQuick.Parent = qCard
    Instance.new("UICorner", bQuick).CornerRadius = UDim.new(0, 6)
    FunMod.QuickSpawnBtn = bQuick

    local qLbl = Instance.new("TextLabel")
    qLbl.Size = UDim2.new(0.58, -10, 0, 30)
    qLbl.Position = UDim2.new(0.42, 2, 0, 6)
    qLbl.BackgroundColor3 = Color3.fromRGB(11, 18, 40)
    qLbl.Text = "Dài khối tạo nhanh: 30.0 st"
    qLbl.TextColor3 = Color3.fromRGB(74, 222, 128)
    qLbl.Font = Enum.Font.GothamBold
    qLbl.TextSize = 11
    qLbl.Parent = qCard
    Instance.new("UICorner", qLbl).CornerRadius = UDim.new(0, 6)
    FunMod.QuickLenValLbl = qLbl

    local qSub = Instance.new("TextButton")
    qSub.Size = UDim2.new(0.5, -10, 0, 26)
    qSub.Position = UDim2.new(0, 8, 0, 41)
    qSub.BackgroundColor3 = Color3.fromRGB(20, 36, 72)
    qSub.Text = "- Chiều dài tạo nhanh (5 st)"
    qSub.TextColor3 = Color3.fromRGB(186, 230, 253)
    qSub.Font = Enum.Font.GothamBold
    qSub.TextSize = 11
    qSub.Parent = qCard
    Instance.new("UICorner", qSub).CornerRadius = UDim.new(0, 6)
    FunMod.QMinusBtn = qSub

    local qAdd = Instance.new("TextButton")
    qAdd.Size = UDim2.new(0.5, -10, 0, 26)
    qAdd.Position = UDim2.new(0.5, 2, 0, 41)
    qAdd.BackgroundColor3 = Color3.fromRGB(20, 36, 72)
    qAdd.Text = "+ Chiều dài tạo nhanh (5 st)"
    qAdd.TextColor3 = Color3.fromRGB(186, 230, 253)
    qAdd.Font = Enum.Font.GothamBold
    qAdd.TextSize = 11
    qAdd.Parent = qCard
    Instance.new("UICorner", qAdd).CornerRadius = UDim.new(0, 6)
    FunMod.QPlusBtn = qAdd

    addSectionHeader(FunPage, "2. KHUNG 3 TẤM KÍNH / TƯỜNG (ÁP DỤNG CHO TẤT CẢ PART ĐÃ LƯU)")
    FunMod.GlassToggleBtn = addButton(FunPage, "3 Tấm kính/tường (Tất cả Part): ĐANG BẬT", function() end)

    addSectionHeader(FunPage, "3. TINH CHỈNH DÀY / MỎNG / RỘNG / CAO / TỐC ĐỘ PART")
    local function addFunStep(label, propKey, minVal, maxVal, step, fmtStr)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -8, 0, 34)
        row.BackgroundColor3 = Color3.fromRGB(14, 24, 52)
        row.Parent = FunPage
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)
        do
            local st = Instance.new("UIStroke")
            st.Color = Color3.fromRGB(30, 80, 130)
            st.Thickness = 1
            st.Parent = row
        end

        local txt = Instance.new("TextLabel")
        txt.Size = UDim2.new(1, -150, 1, 0)
        txt.Position = UDim2.new(0, 12, 0, 0)
        txt.BackgroundTransparency = 1
        txt.Text = label
        txt.TextColor3 = Color3.fromRGB(186, 230, 253)
        txt.Font = Enum.Font.GothamSemibold
        txt.TextSize = 12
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

        local defaultKey = ({ thickness = "PartThickness", width = "PartWidth", wallHeight = "WallHeight", speed = "PartSpeed" })[propKey]

        local function curVal()
            for _, e in ipairs(FunMod.Items) do
                if e.id == FunMod.SelectedId then return e[propKey] end
            end
            return FunMod[defaultKey]
        end

        local function sync()
            valLabel.Text = string.format(fmtStr, curVal())
        end
        sync()

        local function stepBy(delta)
            local nv = math.clamp(math.floor((curVal() + delta) * 100 + 0.5) / 100, minVal, maxVal)
            FunMod[defaultKey] = nv
            if typeof(getgenv().SAR_FunSetProp) == "function" then
                getgenv().SAR_FunSetProp(propKey, nv)
            end
            sync()
        end

        minus.MouseButton1Click:Connect(function() stepBy(-step) end)
        plus.MouseButton1Click:Connect(function() stepBy(step) end)
        return sync
    end

    FunMod.SyncThick  = addFunStep("Độ dày / mỏng tấm Part", "thickness", 0.10, 4.00, 0.10, "%.2f st")
    FunMod.SyncWidth  = addFunStep("Chiều rộng tấm Part", "width", 4.0, 40.0, 1.0, "%.1f st")
    FunMod.SyncHeight = addFunStep("Chiều cao 3 tấm kính/tường", "wallHeight", 2.0, 20.0, 0.5, "%.1f st")
    FunMod.SyncSpeed  = addFunStep("Tốc độ đẩy Part", "speed", 0, 300, 10, "%d st/s")

    addSectionHeader(FunPage, "4. ẨN TOÀN BỘ BĂNG CHUYỀN NHƯ KHÔNG TỒN TẠI")
    FunMod.HideAllFunBtn = addButton(FunPage, "Ẩn toàn bộ băng chuyền như không tồn tại: TẮT", function() end)
    FunMod.HideAllFunBtn.BackgroundColor3 = Color3.fromRGB(20, 36, 72)

    addSectionHeader(FunPage, "5. DANH SÁCH PART ĐÃ TẠO (CLICK CHỌN / XÓA)")
    FunMod.ClearAllFunBtn = addButton(FunPage, "Xóa tất cả tấm Part đã lưu", function() end)
    FunMod.ClearAllFunBtn.BackgroundColor3 = Color3.fromRGB(185, 28, 28)

    local lCard = Instance.new("Frame")
    lCard.Size = UDim2.new(1, -8, 0, 130)
    lCard.BackgroundColor3 = Color3.fromRGB(12, 20, 44)
    lCard.Parent = FunPage
    Instance.new("UICorner", lCard).CornerRadius = UDim.new(0, 8)
    do
        local st = Instance.new("UIStroke")
        st.Color = Color3.fromRGB(56, 189, 248)
        st.Thickness = 1
        st.Parent = lCard
    end

    local sScroll = Instance.new("ScrollingFrame")
    sScroll.Size = UDim2.new(1, -10, 1, -10)
    sScroll.Position = UDim2.new(0, 5, 0, 5)
    sScroll.BackgroundTransparency = 1
    sScroll.ScrollBarThickness = 4
    sScroll.ScrollBarImageColor3 = Color3.fromRGB(56, 189, 248)
    sScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    sScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    sScroll.Parent = lCard
    FunMod.SavedScroll = sScroll

    local sLay = Instance.new("UIListLayout")
    sLay.Padding = UDim.new(0, 4)
    sLay.Parent = sScroll
end)
if not funUIOk then warn("[SAR Hub] Fun UI: " .. tostring(funUIError)) end

-- ============================================================================
-- LOGIC 1: AUTO LOOT + FIXED 10X/OWNED LIMIT
-- ============================================================================
local function shouldLootObject(obj, part)
    if not obj or not obj.Parent or not part or not part.Parent then
        return false
    end

    -- Giữ nguyên vùng cấm Zone
    if isPositionInAnyZone(part.Position) then
        return false
    end

    -- Đã mở khóa Fuel, bỏ kiểm tra Balo & bỏ chặn giới hạn 10x cho cả 2 chế độ
    if cfg.LootAll then
        return true
    end

    if cfg.LootByCategory then
        local cat = classifyLootCategory(obj)
        return cfg.LootCategories[cat] == true
    end

    return false
end

local recentItemAttempt = setmetatable({}, { __mode = "k" })
local droppedItemSpawnedAt = setmetatable({}, { __mode = "k" })

if DroppedItemsFolder then
    table.insert(Connections, DroppedItemsFolder.ChildAdded:Connect(function(child)
        if Running and child then
            droppedItemSpawnedAt[child] = os.clock()
        end
    end))
end

local function triggerDragDetectorIfPresent(rootObj)
    if not rootObj then return end
    local drag = rootObj:FindFirstChildWhichIsA("DragDetector", true)
    if drag then
        pcall(function()
            if typeof(firesignal) == "function" then
                if drag.DragStart then firesignal(drag.DragStart) end
                if drag.DragEnd then firesignal(drag.DragEnd) end
            end
        end)
    end
end

local function executePickup(item, part, hrp)
    local now = os.clock()
    local isFuel = isFuelObject(item)
    local cooldown = isFuel and 0.18 or 0.06
    if recentItemAttempt[item] and (now - recentItemAttempt[item]) < cooldown then
        return
    end
    recentItemAttempt[item] = now

    recordLimitedEquipAttempt(item)

    -- Fuel chỉ dùng duy nhất AdjustBackpackRemote để tránh xung đột remote làm bốc hơi Fuel
    if isFuel then
        if cfg.UseBackpackRemote and AdjustBackpackRemote then
            pcall(function() AdjustBackpackRemote:FireServer(item) end)
        end
        return
    end

    local targets = { item }
    if item.Parent and item.Parent ~= DroppedItemsFolder and (item.Parent:IsA("Model") or item.Parent:IsA("Tool")) then
        table.insert(targets, item.Parent)
    end

    for _, targetObj in ipairs(targets) do
        local netRemote = targetObj:FindFirstChild("RequestNetworkOwnership", true)
        if netRemote and netRemote:IsA("RemoteEvent") then
            pcall(function() netRemote:FireServer() end)
        end

        if cfg.UsePickUpRemote and PickUpItemRemote then
            pcall(function() PickUpItemRemote:FireServer(targetObj) end)
        end
        if cfg.UseBackpackRemote and AdjustBackpackRemote then
            pcall(function() AdjustBackpackRemote:FireServer(targetObj) end)
        end

        triggerDragDetectorIfPresent(targetObj)
    end

    if cfg.UseTouch and firetouchinterest and part then
        pcall(function()
            firetouchinterest(hrp, part, 0)
            firetouchinterest(hrp, part, 1)
        end)
    end

    if cfg.UsePrompt and fireproximityprompt then
        local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
            or (item.Parent and item.Parent ~= DroppedItemsFolder and item.Parent:FindFirstChildWhichIsA("ProximityPrompt", true))
        if prompt then
            pcall(function() fireproximityprompt(prompt) end)
        end
    end
end

local function collectDroppedItems()
    local results = {}
    if not DroppedItemsFolder then return results end
    for _, child in ipairs(DroppedItemsFolder:GetChildren()) do
        if child:IsA("Model") or child:IsA("Tool") or child:IsA("BasePart") then
            table.insert(results, child)
        end
    end
    return results
end

task.spawn(function()
    while Running do
        if cfg.LootEnabled then
            local _, hrp = getCharacter()
            DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")

            if hrp and DroppedItemsFolder then
                local items = collectDroppedItems()
                local batchCount = 0
                local nowLoop = os.clock()
                for _, item in ipairs(items) do
                    local part = getTargetPart(item)
                    if part and part.Parent then
                        local dist = (hrp.Position - part.Position).Magnitude
                        local spawnedAt = droppedItemSpawnedAt[item]
                        local isJustDroppedNearPlayer = spawnedAt and (nowLoop - spawnedAt) < 0.75 and dist < 6
                        if dist <= cfg.PickupRadius and not isJustDroppedNearPlayer and shouldLootObject(item, part) then
                            executePickup(item, part, hrp)
                            batchCount = batchCount + 1
                            if batchCount >= 20 then
                                batchCount = 0
                                task.wait(0.01)
                            end
                        end
                    end
                end
            end
        end
        task.wait(math.max(0.02, tonumber(cfg.PickupDelay) or 0.08))
    end
end)

-- ============================================================================
-- LOGIC 2: KILL AURA + MÔ PHỎNG VUNG VŨ KHÍ KHÔNG CHIẾM CHUỘT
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
                        task.wait(0.2)
                    end
                else
                    task.wait(0.05)
                end
            else
                task.wait(0.3)
            end
        else
            task.wait(0.2)
        end
    end
end)

-- ============================================================================
-- LOGIC 3, 4 & 5: VÒNG LẶP CẬP NHẬT ESP KHOẢNG CÁCH + MOVEMENT + ZONE
-- ============================================================================
task.spawn(function()
    while Running do
        if cfg.ESPEnabled then
            pcall(updateESPVisuals)
        end
        task.wait(0.2)
    end
end)

table.insert(Connections, RunService.RenderStepped:Connect(function()
    if not Running then return end

    local char, myHRP, hum = getCharacter()

    if cfg.SeeZone or activeDraftZoneStart then
        pcall(updateZoneVisuals)
    end

    if char and hum and hum.Health > 0 then
        local lockSpeedActive = cfg.SpeedHack == true
        local boostFeatureActive = cfg.PulseSpeed == true
        local isCurrentlyBoosting = false

        if boostFeatureActive then
            local activeDur = math.max(0.2, tonumber(cfg.PulseActiveTime) or 2.0)
            local restDur = math.max(0.2, tonumber(cfg.PulseRestTime) or 2.0)
            local totalCycle = activeDur + restDur
            if pulseCycleStart <= 0 then
                pulseCycleStart = os.clock()
            end
            local elapsed = (os.clock() - pulseCycleStart) % totalCycle
            isCurrentlyBoosting = (elapsed < activeDur)
            pulseIsBoosting = isCurrentlyBoosting
        else
            pulseIsBoosting = false
        end

        if lockSpeedActive or boostFeatureActive then
            if not speedWasControlled then
                local cur = hum.WalkSpeed
                capturedBaseWalkSpeed = (cur > 0 and cur <= 24) and cur or DEFAULT_GAME_WALKSPEED
                speedWasControlled = true
            end

            if isCurrentlyBoosting then
                -- Đang trong thời gian Boost tạm thời: áp dụng tốc độ Boost đã set
                hum.WalkSpeed = tonumber(cfg.PulseWalkSpeed) or 40
            elseif lockSpeedActive then
                -- Hết thời gian Boost (hoặc chỉ bật Speed Hack): giữ ở mức WalkSpeed Lock đã set
                hum.WalkSpeed = tonumber(cfg.WalkSpeed) or 26
            else
                -- Chỉ bật Speed Boost và đang ở pha nghỉ (không bật Speed Hack): trả về tốc độ gốc của game
                local targetBase = capturedBaseWalkSpeed or DEFAULT_GAME_WALKSPEED
                if targetBase > 24 then targetBase = DEFAULT_GAME_WALKSPEED end
                hum.WalkSpeed = targetBase
            end
        elseif speedWasControlled then
            -- Tắt cả Speed Hack lẫn Speed Boost: trả về mặc định như cũ của game
            restoreDefaultGameSpeed()
        end

        if cfg.AutoSprint and hum.MoveDirection.Magnitude > 0.05 then
            if not lockSpeedActive and not isCurrentlyBoosting then
                hum.WalkSpeed = math.max(hum.WalkSpeed, 24)
            end
        end

        if cfg.BunnyHop and hum.MoveDirection.Magnitude > 0.05 then
            local state = hum:GetState()
            if state == Enum.HumanoidStateType.Landed or state == Enum.HumanoidStateType.Running then
                hum.Jump = true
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

        if cfg.FastReload then
            if typeof(getgenv().SAR_ApplyFastReload) == "function" then
                pcall(getgenv().SAR_ApplyFastReload, char, hum)
            end
        elseif getgenv().SAR_FastReloadWasActive then
            if typeof(getgenv().SAR_RestoreReloadStats) == "function" then
                pcall(getgenv().SAR_RestoreReloadStats)
            end
        end

        if cfg.FastSwing then
            if typeof(getgenv().SAR_ApplyFastSwing) == "function" then
                pcall(getgenv().SAR_ApplyFastSwing, char, hum)
            end
        elseif getgenv().SAR_FastSwingWasActive then
            if typeof(getgenv().SAR_RestoreSwingStats) == "function" then
                pcall(getgenv().SAR_RestoreSwingStats)
            end
        end
    end
end))

-- // FAST RELOAD HELPER (LƯU GIÁ TRỊ GỐC, RÚT NGẮN THỜI GIAN THAY ĐẠN & TUA NHANH ANIMATION) //
local OriginalReloadValues = setmetatable({}, { __mode = "k" })
local OriginalReloadAttrs = setmetatable({}, { __mode = "k" })
getgenv().SAR_FastReloadWasActive = false

local function isReloadTimeKey(lowerKey)
    if string.find(lowerKey, "reload", 1, true) then
        if string.find(lowerKey, "time", 1, true)
            or string.find(lowerKey, "dur", 1, true)
            or string.find(lowerKey, "delay", 1, true)
            or string.find(lowerKey, "cooldown", 1, true)
            or lowerKey == "reload" then
            return true
        end
    end
    return false
end

local function isReloadRateKey(lowerKey)
    if string.find(lowerKey, "reload", 1, true) then
        if string.find(lowerKey, "speed", 1, true)
            or string.find(lowerKey, "rate", 1, true)
            or string.find(lowerKey, "mult", 1, true) then
            return true
        end
    end
    return false
end

local function applyFastReloadToInstance(inst, timeScale, speedMult)
    if not inst then return end

    local attrs = inst:GetAttributes()
    for attrName, val in pairs(attrs) do
        if typeof(val) == "number" and val > 0 then
            local lk = string.lower(attrName)
            if isReloadTimeKey(lk) or isReloadRateKey(lk) then
                OriginalReloadAttrs[inst] = OriginalReloadAttrs[inst] or {}
                if OriginalReloadAttrs[inst][attrName] == nil then
                    OriginalReloadAttrs[inst][attrName] = val
                end
                local orig = OriginalReloadAttrs[inst][attrName]
                local targetVal = isReloadTimeKey(lk) and math.max(0.08, orig * timeScale) or (orig * speedMult)
                if math.abs(val - targetVal) > 0.001 then
                    pcall(function() inst:SetAttribute(attrName, targetVal) end)
                end
            end
        end
    end

    for _, desc in ipairs(inst:GetDescendants()) do
        if desc:IsA("NumberValue") or desc:IsA("IntValue") then
            local lk = string.lower(desc.Name)
            if (isReloadTimeKey(lk) or isReloadRateKey(lk)) and desc.Value > 0 then
                if OriginalReloadValues[desc] == nil then
                    OriginalReloadValues[desc] = desc.Value
                end
                local orig = OriginalReloadValues[desc]
                local rawTarget = isReloadTimeKey(lk) and math.max(0.08, orig * timeScale) or (orig * speedMult)
                local targetVal = desc:IsA("IntValue") and math.max(1, math.floor(rawTarget + 0.5)) or rawTarget
                if math.abs(desc.Value - targetVal) > 0.001 then
                    pcall(function() desc.Value = targetVal end)
                end
            end
        end
    end
end

getgenv().SAR_ApplyFastReload = function(char, hum)
    getgenv().SAR_FastReloadWasActive = true
    local bonusPct = math.clamp(tonumber(cfg.ReloadSpeedBonus) or 50, 10, 85)
    local timeScale = math.max(0.15, 1 - (bonusPct / 100))
    local speedMult = 1 / timeScale

    local containers = { char, LocalPlayer:FindFirstChild("Backpack") }
    for _, cont in ipairs(containers) do
        if cont then
            applyFastReloadToInstance(cont, timeScale, speedMult)
            for _, tool in ipairs(cont:GetChildren()) do
                if tool:IsA("Tool") and not isMeleeWeapon(tool) then
                    applyFastReloadToInstance(tool, timeScale, speedMult)
                end
            end
        end
    end

    -- Tua nhanh AnimationTrack nạp đạn nếu game đồng bộ thời điểm nạp xong theo Animation
    if hum then
        local animator = hum:FindFirstChildOfClass("Animator")
        if animator then
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                local tName = string.lower(tostring(track.Name or ""))
                if string.find(tName, "reload", 1, true) then
                    pcall(function()
                        if math.abs(track.Speed - speedMult) > 0.05 then
                            track:AdjustSpeed(speedMult)
                        end
                    end)
                end
            end
        end
    end
end

getgenv().SAR_RestoreReloadStats = function()
    getgenv().SAR_FastReloadWasActive = false
    for inst, attrMap in pairs(OriginalReloadAttrs) do
        if inst and inst.Parent then
            for attrName, origVal in pairs(attrMap) do
                pcall(function() inst:SetAttribute(attrName, origVal) end)
            end
        end
    end
    for valObj, origVal in pairs(OriginalReloadValues) do
        if valObj and valObj.Parent then
            pcall(function() valObj.Value = origVal end)
        end
    end
    OriginalReloadAttrs = setmetatable({}, { __mode = "k" })
    OriginalReloadValues = setmetatable({}, { __mode = "k" })
end

-- // FAST SWING HELPER (RÚT NGẮN COOLDOWN/DELAY & TUA NHANH ANIMATION VŨ KHÍ CẬN CHIẾN) //
local OriginalSwingValues = setmetatable({}, { __mode = "k" })
local OriginalSwingAttrs = setmetatable({}, { __mode = "k" })
getgenv().SAR_FastSwingWasActive = false

local function isSwingCooldownKey(lowerKey)
    if string.find(lowerKey, "swing", 1, true)
        or string.find(lowerKey, "attack", 1, true)
        or string.find(lowerKey, "slash", 1, true)
        or string.find(lowerKey, "hit", 1, true)
        or string.find(lowerKey, "melee", 1, true)
        or string.find(lowerKey, "cooldown", 1, true)
        or string.find(lowerKey, "debounce", 1, true) then
        if string.find(lowerKey, "time", 1, true)
            or string.find(lowerKey, "delay", 1, true)
            or string.find(lowerKey, "cooldown", 1, true)
            or string.find(lowerKey, "debounce", 1, true)
            or string.find(lowerKey, "cd", 1, true)
            or string.find(lowerKey, "dur", 1, true) then
            return true
        end
    end
    return false
end

local function isSwingSpeedRateKey(lowerKey)
    if string.find(lowerKey, "swing", 1, true)
        or string.find(lowerKey, "attack", 1, true)
        or string.find(lowerKey, "slash", 1, true)
        or string.find(lowerKey, "melee", 1, true) then
        if string.find(lowerKey, "speed", 1, true)
            or string.find(lowerKey, "rate", 1, true)
            or string.find(lowerKey, "mult", 1, true) then
            return true
        end
    end
    return false
end

local function applyFastSwingToInstance(inst, timeScale, speedMult)
    if not inst then return end

    local attrs = inst:GetAttributes()
    for attrName, val in pairs(attrs) do
        if typeof(val) == "number" and val > 0 then
            local lk = string.lower(attrName)
            if isSwingCooldownKey(lk) or isSwingSpeedRateKey(lk) then
                OriginalSwingAttrs[inst] = OriginalSwingAttrs[inst] or {}
                if OriginalSwingAttrs[inst][attrName] == nil then
                    OriginalSwingAttrs[inst][attrName] = val
                end
                local orig = OriginalSwingAttrs[inst][attrName]
                local targetVal = isSwingCooldownKey(lk) and math.max(0.05, orig * timeScale) or (orig * speedMult)
                if math.abs(val - targetVal) > 0.001 then
                    pcall(function() inst:SetAttribute(attrName, targetVal) end)
                end
            end
        end
    end

    for _, desc in ipairs(inst:GetDescendants()) do
        if desc:IsA("NumberValue") or desc:IsA("IntValue") then
            local lk = string.lower(desc.Name)
            if (isSwingCooldownKey(lk) or isSwingSpeedRateKey(lk)) and desc.Value > 0 then
                if OriginalSwingValues[desc] == nil then
                    OriginalSwingValues[desc] = desc.Value
                end
                local orig = OriginalSwingValues[desc]
                local rawTarget = isSwingCooldownKey(lk) and math.max(0.05, orig * timeScale) or (orig * speedMult)
                local targetVal = desc:IsA("IntValue") and math.max(1, math.floor(rawTarget + 0.5)) or rawTarget
                if math.abs(desc.Value - targetVal) > 0.001 then
                    pcall(function() desc.Value = targetVal end)
                end
            end
        end
    end
end

getgenv().SAR_ApplyFastSwing = function(char, hum)
    getgenv().SAR_FastSwingWasActive = true
    local bonusPct = math.clamp(tonumber(cfg.SwingSpeedBonus) or 50, 10, 85)
    local timeScale = math.max(0.15, 1 - (bonusPct / 100))
    local speedMult = 1 / timeScale

    local containers = { char, LocalPlayer:FindFirstChild("Backpack") }
    for _, cont in ipairs(containers) do
        if cont then
            applyFastSwingToInstance(cont, timeScale, speedMult)
            for _, tool in ipairs(cont:GetChildren()) do
                if tool:IsA("Tool") and isMeleeWeapon(tool) then
                    applyFastSwingToInstance(tool, timeScale, speedMult)
                end
            end
        end
    end

    -- Tua nhanh AnimationTrack vung/chém cận chiến
    if hum then
        local animator = hum:FindFirstChildOfClass("Animator")
        if animator then
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                local tName = string.lower(tostring(track.Name or ""))
                if string.find(tName, "swing", 1, true)
                    or string.find(tName, "attack", 1, true)
                    or string.find(tName, "slash", 1, true)
                    or string.find(tName, "hit", 1, true)
                    or string.find(tName, "melee", 1, true) then
                    pcall(function()
                        if math.abs(track.Speed - speedMult) > 0.05 then
                            track:AdjustSpeed(speedMult)
                        end
                    end)
                end
            end
        end
    end
end

getgenv().SAR_RestoreSwingStats = function()
    getgenv().SAR_FastSwingWasActive = false
    for inst, attrMap in pairs(OriginalSwingAttrs) do
        if inst and inst.Parent then
            for attrName, origVal in pairs(attrMap) do
                pcall(function() inst:SetAttribute(attrName, origVal) end)
            end
        end
    end
    for valObj, origVal in pairs(OriginalSwingValues) do
        if valObj and valObj.Parent then
            pcall(function() valObj.Value = origVal end)
        end
    end
    OriginalSwingAttrs = setmetatable({}, { __mode = "k" })
    OriginalSwingValues = setmetatable({}, { __mode = "k" })
end

-- ============================================================================
-- SHOTAURA + AI v42 (GROUNDED BUNNY JUMP EVADE + SMART BLOCKCAST PATHFINDING)
-- ============================================================================
local _ = (function()
local PathfindingService = game:GetService("PathfindingService")
local lastShotAuraFireAt = 0
local lastFollowPathComputeAt = 0
local followWaypoints = nil
local followWpIndex = 2
local followPathGoalPos = nil
local zombieFirstSeenAt = setmetatable({}, { __mode = "k" })

local stuckCheckOrigin = nil
local stuckCheckAt = 0
local unstuckSidestepDir = nil
local unstuckUntil = 0

local VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end) and game:GetService("VirtualInputManager") or nil
local lastGroundedJumpAt = 0

-- Kiểm tra chạm đất thực tế bằng Raycast xuống chân + FloorMaterial (tránh bị kẹt trạng thái HumanoidState của game)
local function isCharacterGrounded(char, hrp, hum)
    if not char or not hrp or not hum then return false end
    if hum.FloorMaterial ~= Enum.Material.Air then
        return true
    end
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { char, ESPHolderFolder, ZoneVisualsFolder, DroppedItemsFolder }
    local downHit = workspace:Raycast(hrp.Position, Vector3.new(0, -3.7, 0), rp)
    return downHit ~= nil
end

-- Nhảy tự nhiên khi chạm đất (kết hợp hum.Jump + phím Space ảo để game nhận nhảy 100%, không nhảy giữa trời như Inf Jump)
local function triggerGroundedJump(hum)
    if not hum or not hum.Parent then return false end
    local char = hum.Parent
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not isCharacterGrounded(char, hrp, hum) then
        return false
    end
    local now = os.clock()
    if (now - lastGroundedJumpAt) < 0.22 then
        return false
    end
    lastGroundedJumpAt = now

    hum.Jump = true
    if VirtualInputManager then
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
            task.delay(0.05, function()
                pcall(function()
                    VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
                end)
            end)
        end)
    end
    return true
end

-- Phát hiện hàng rào thấp chắn ngang trước mặt (tầm đầu gối có vật cản, tầm ngực thoáng) để nhảy qua ngay
local function checkLowFenceAheadAndJump(char, hrp, hum, moveTargetPos)
    if not char or not hrp or not hum or not moveTargetPos then return end
    local flatDir = Vector3.new(moveTargetPos.X - hrp.Position.X, 0, moveTargetPos.Z - hrp.Position.Z)
    if flatDir.Magnitude < 0.4 then return end
    local dir = flatDir.Unit

    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { char, ESPHolderFolder, ZoneVisualsFolder, DroppedItemsFolder }

    local kneeOrigin = hrp.Position - Vector3.new(0, 1.3, 0)
    local chestOrigin = hrp.Position + Vector3.new(0, 1.4, 0)

    local kneeHit = workspace:Raycast(kneeOrigin, dir * 3.8, rp)
    if kneeHit and kneeHit.Instance and kneeHit.Instance.CanCollide then
        local chestHit = workspace:Raycast(chestOrigin, dir * 3.8, rp)
        if not chestHit then
            triggerGroundedJump(hum)
        end
    end
end

local function isHostileZombieOrMob(obj)
    if not obj or not obj:IsA("Model") or obj == LocalPlayer.Character then
        return false
    end
    if Players:GetPlayerFromCharacter(obj) ~= nil or obj:GetAttribute("Player") == true or obj:GetAttribute("Friendly") == true then
        return false
    end
    local lowerName = string.lower(tostring(obj.Name or ""))
    if string.find(lowerName, "survivor", 1, true) or string.find(lowerName, "friendly", 1, true) then
        return false
    end
    local hum = obj:FindFirstChildOfClass("Humanoid")
    local root = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj.PrimaryPart
    if not hum or hum.Health <= 0 or not root then
        return false
    end
    return true, hum, root
end

local function isBurrowingOrFreshSpawn(obj, rootPart)
    if not obj or not rootPart then return false end
    local now = os.clock()
    if not zombieFirstSeenAt[obj] then
        zombieFirstSeenAt[obj] = now
    end
    local age = now - zombieFirstSeenAt[obj]
    if age <= 1.35 then
        return true
    end

    local vel = rootPart.AssemblyLinearVelocity
    if vel.Y > 3.5 then
        return true
    end

    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    rp.FilterDescendantsInstances = { obj, LocalPlayer.Character, ESPHolderFolder, ZoneVisualsFolder }
    local groundRay = workspace:Raycast(rootPart.Position + Vector3.new(0, 1.0, 0), Vector3.new(0, -6.0, 0), rp)
    if not groundRay or groundRay.Distance > 4.2 then
        return true
    end

    return false
end

local function collectOtherPlayerChars(myChar)
    local ignoreList = { myChar, ESPHolderFolder, ZoneVisualsFolder, DroppedItemsFolder }
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            table.insert(ignoreList, plr.Character)
        end
    end
    return ignoreList
end

local function hasUnobstructedLineOfSight(char, originPos, targetModel, targetPart)
    if not char or not originPos or not targetModel or not targetPart then
        return false
    end
    local delta = targetPart.Position - originPos
    if delta.Magnitude <= 0.25 then
        return true
    end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = collectOtherPlayerChars(char)

    local hit = workspace:Raycast(originPos, delta, params)
    if not hit then
        return true
    end
    if hit.Instance == targetPart or hit.Instance == targetModel or hit.Instance:IsDescendantOf(targetModel) then
        return true
    end
    return false
end

-- Kiểm tra hành lang di chuyển theo thể tích thân người (Blockcast) để không bị đánh lừa bởi rào lưới/vách lều
local function hasClearWalkCorridor(char, fromPos, toPos)
    if not char or not fromPos or not toPos then return false end
    local flatDelta = Vector3.new(toPos.X - fromPos.X, 0, toPos.Z - fromPos.Z)
    local dist = flatDelta.Magnitude
    if dist < 1.5 then return true end
    if dist > 38 then return false end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = collectOtherPlayerChars(char)

    local boxCF = CFrame.lookAt(fromPos + Vector3.new(0, 0.3, 0), Vector3.new(toPos.X, fromPos.Y + 0.3, toPos.Z))
    local boxSize = Vector3.new(2.4, 3.2, 0.5)
    local hit = workspace:Blockcast(boxCF, boxSize, flatDelta, params)
    if hit then
        return false
    end
    return true
end

local function getBodyAimPart(zombieModel, rootPart)
    local torso = zombieModel:FindFirstChild("Torso") or zombieModel:FindFirstChild("UpperTorso")
    if torso and torso:IsA("BasePart") then
        return torso
    end
    if rootPart and rootPart:IsA("BasePart") then
        return rootPart
    end
    return zombieModel:FindFirstChild("Head")
end

local function getPredictedAimPosition(zombieModel, aimPart, rootPart, isBurrowSpawn)
    local basePos = aimPart.Position
    local vel = Vector3.zero
    if rootPart and rootPart:IsA("BasePart") then
        vel = rootPart.AssemblyLinearVelocity
    elseif aimPart:IsA("BasePart") then
        vel = aimPart.AssemblyLinearVelocity
    end

    local horizVel = Vector3.new(vel.X, 0, vel.Z)
    if horizVel.Magnitude > 1.5 then
        local leadFactor = isBurrowSpawn and 0.05 or 0.09
        basePos = basePos + (horizVel * leadFactor)
    end
    return basePos
end

local function findNearestClearZombieTarget(char, hrp, maxRange)
    local bestPart = nil
    local bestAimPos = nil
    local bestDist = maxRange
    local bestIsBurrow = false
    local origin = (Camera and Camera.CFrame.Position) or (hrp.Position + Vector3.new(0, 1.8, 0))

    CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")
    local container = CharactersFolder or workspace

    for _, obj in ipairs(container:GetChildren()) do
        local ok, hum, root = isHostileZombieOrMob(obj)
        if ok and hum.Health > 0 then
            local burrowSpawn = isBurrowingOrFreshSpawn(obj, root)
            local head = obj:FindFirstChild("Head")
            local bodyPart = getBodyAimPart(obj, root)
            local aimPart = burrowSpawn and (bodyPart or head or root) or ((head and head:IsA("BasePart")) and head or bodyPart or root)

            if aimPart then
                local dist = (hrp.Position - aimPart.Position).Magnitude
                if dist <= bestDist then
                    if hasUnobstructedLineOfSight(char, origin, obj, aimPart)
                        or (burrowSpawn and bodyPart and hasUnobstructedLineOfSight(char, origin, obj, bodyPart)) then
                        local chosenPart = (burrowSpawn and bodyPart) and bodyPart or aimPart
                        bestDist = dist
                        bestPart = chosenPart
                        bestAimPos = getPredictedAimPosition(obj, chosenPart, root, burrowSpawn)
                        bestIsBurrow = burrowSpawn
                    end
                end
            end
        end
    end

    return bestPart, bestAimPos, bestDist, bestIsBurrow
end

local function getChosenFollowPlayerHRP()
    if not selectedFollowPlayerName then return nil end
    local plr = Players:FindFirstChild(selectedFollowPlayerName)
    if not plr or plr == LocalPlayer or not plr.Character then return nil end
    local tHRP = plr.Character:FindFirstChild("HumanoidRootPart")
    local tHum = plr.Character:FindFirstChildOfClass("Humanoid")
    if not tHRP or not tHRP.Parent or not tHum or tHum.Health <= 0 then return nil end
    return tHRP, plr.Character
end

-- Tìm điểm đứng khả thi quanh người chơi mục tiêu (tránh điểm sau lưng rơi vào tường/ngoài rào)
local function resolveReachableAnchorNearPlayer(char, targetHRP, desiredOffset)
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = collectOtherPlayerChars(char)

    local backDir = -targetHRP.CFrame.LookVector
    local flatBack = Vector3.new(backDir.X, 0, backDir.Z)
    if flatBack.Magnitude < 0.1 then
        flatBack = Vector3.new(0, 0, 1)
    else
        flatBack = flatBack.Unit
    end

    local candidateAngles = { 0, 40, -40, 85, -85, 135, -135, 180 }
    local radius = math.clamp(desiredOffset, 3.5, 9.0)

    for _, deg in ipairs(candidateAngles) do
        local dir = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(flatBack)
        local wallCheck = workspace:Raycast(targetHRP.Position, dir * radius, rayParams)
        if not wallCheck then
            local candPos = targetHRP.Position + (dir * radius)
            local floorRay = workspace:Raycast(candPos + Vector3.new(0, 3.0, 0), Vector3.new(0, -9.0, 0), rayParams)
            if floorRay and floorRay.Normal.Y >= 0.68 and floorRay.Material ~= Enum.Material.Water then
                return Vector3.new(candPos.X, floorRay.Position.Y + 2.5, candPos.Z)
            end
        end
    end

    return targetHRP.Position
end

local function findUnstuckSidestepDir(char, hrp, towardPos)
    local toGoal = towardPos - hrp.Position
    local flatGoal = Vector3.new(toGoal.X, 0, toGoal.Z)
    local baseDir = (flatGoal.Magnitude > 0.2) and flatGoal.Unit or hrp.CFrame.LookVector

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = collectOtherPlayerChars(char)

    local angles = { 80, -80, 120, -120, 45, -45, 160, -160 }
    local bestDir = nil
    local bestScore = -math.huge

    for _, deg in ipairs(angles) do
        local dir = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(baseDir)
        local rLow = workspace:Raycast(hrp.Position - Vector3.new(0, 0.8, 0), dir * 6.5, rayParams)
        local rMid = workspace:Raycast(hrp.Position + Vector3.new(0, 0.6, 0), dir * 6.5, rayParams)
        local clearLow = rLow and rLow.Distance or 6.5
        local clearMid = rMid and rMid.Distance or 6.5
        local clearance = math.min(clearLow, clearMid)

        if clearance >= 2.6 then
            local probe = hrp.Position + (dir * math.min(6.0, clearance - 0.5))
            local ground = workspace:Raycast(probe + Vector3.new(0, 2.0, 0), Vector3.new(0, -6.5, 0), rayParams)
            local safeGround = ground and ground.Normal.Y >= 0.68 and ground.Material ~= Enum.Material.Water
            if safeGround then
                local score = clearance * 3.0 + (baseDir:Dot(dir) * 1.5)
                if score > bestScore then
                    bestScore = score
                    bestDir = dir
                end
            end
        end
    end

    return bestDir or CFrame.Angles(0, math.rad(90), 0):VectorToWorldSpace(baseDir)
end

local function computeZombieEvasionMove(char, hrp, hum, evadeRadius, followHRP)
    CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")
    local container = CharactersFolder or workspace

    local pushVec = Vector3.zero
    local threatCount = 0

    for _, obj in ipairs(container:GetChildren()) do
        local ok, zHum, zRoot = isHostileZombieOrMob(obj)
        if ok and zHum.Health > 0 and zRoot then
            local offset = hrp.Position - zRoot.Position
            local flatOffset = Vector3.new(offset.X, 0, offset.Z)
            local dist = flatOffset.Magnitude
            if dist > 0.01 and dist <= evadeRadius then
                threatCount = threatCount + 1
                local weight = (evadeRadius - dist) / evadeRadius
                pushVec = pushVec + (flatOffset.Unit * (weight * weight + 0.35))
            end
        end
    end

    if threatCount == 0 or pushVec.Magnitude < 0.05 then
        return nil, 0
    end

    local evadeDir = pushVec.Unit
    if followHRP then
        local toFollow = followHRP.Position - hrp.Position
        local flatFollow = Vector3.new(toFollow.X, 0, toFollow.Z)
        if flatFollow.Magnitude > 1 then
            local blended = (evadeDir * 0.72) + (flatFollow.Unit * 0.28)
            if blended.Magnitude > 0.05 then
                evadeDir = blended.Unit
            end
        end
    end

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = collectOtherPlayerChars(char)

    local anglesToTry = { 0, 45, -45, 85, -85, 130, -130 }
    local bestGoal = nil
    local bestScore = -math.huge

    for _, deg in ipairs(anglesToTry) do
        local candDir = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(evadeDir)
        local stepLen = 5.5
        local wallHit = workspace:Raycast(hrp.Position + Vector3.new(0, 0.5, 0), candDir * stepLen, rayParams)
        local clearance = wallHit and wallHit.Distance or stepLen

        if clearance >= 2.8 then
            local probePos = hrp.Position + (candDir * math.min(stepLen, clearance - 0.5))
            local groundHit = workspace:Raycast(probePos + Vector3.new(0, 2.0, 0), Vector3.new(0, -6.5, 0), rayParams)
            local hasSafeGround = groundHit and groundHit.Normal.Y >= 0.68 and groundHit.Material ~= Enum.Material.Water

            if hasSafeGround then
                local alignScore = evadeDir:Dot(candDir) * 4.0 + (clearance / stepLen) * 2.5
                if alignScore > bestScore then
                    bestScore = alignScore
                    bestGoal = probePos
                end
            end
        end
    end

    if not bestGoal then
        bestGoal = hrp.Position + (evadeDir * 4.0)
    end

    -- Nhảy liên tục theo kiểu Bunny Hop mặc định: chỉ nhảy đúng lúc chạm đất, KHÔNG nhảy giữa không trung như Inf Jump
    if cfg.ShotSpamJump then
        triggerGroundedJump(hum)
    end

    return bestGoal, threatCount
end

local function triggerHighAccuracyGunShot(tool)
    if not tool or not tool.Parent then return end
    pcall(function()
        tool:Activate()
    end)
    pcall(function()
        VirtualUser:CaptureController()
        local cx = Camera.ViewportSize.X * 0.5
        local cy = Camera.ViewportSize.Y * 0.5
        VirtualUser:Button1Down(Vector2.new(cx, cy))
        task.wait(0.015)
        VirtualUser:Button1Up(Vector2.new(cx, cy))
    end)
end

table.insert(Connections, RunService.RenderStepped:Connect(function(dt)
    if not Running then return end
    local char, hrp, hum = getCharacter()
    if not char or not hrp or not hum or hum.Health <= 0 then return end

    if cfg.ShotAuraAiEnabled then
        local range = math.max(10, tonumber(cfg.ShotAuraRange) or 140)
        local _, predPos = findNearestClearZombieTarget(char, hrp, range)
        if predPos and Camera then
            local camPos = Camera.CFrame.Position
            local aimCF = CFrame.lookAt(camPos, predPos)
            local alpha = math.clamp((dt or 0.016) * 38, 0.22, 1)
            Camera.CFrame = Camera.CFrame:Lerp(aimCF, alpha)
        end
    end
end))

task.spawn(function()
    local wasStoppedForCombat = false

    while Running do
        if cfg.ShotAuraAiEnabled or cfg.ShotFollowEnabled then
            local char, hrp, hum = getCharacter()
            if char and hrp and hum and hum.Health > 0 then
                local now = os.clock()
                local followHRP = nil
                if cfg.ShotFollowEnabled then
                    followHRP = getChosenFollowPlayerHRP()
                end

                local range = math.max(10, tonumber(cfg.ShotAuraRange) or 140)
                local aimPart, predPos, _, isBurrowSpawn = nil, nil, math.huge, false
                if cfg.ShotAuraAiEnabled then
                    aimPart, predPos, _, isBurrowSpawn = findNearestClearZombieTarget(char, hrp, range)
                end

                local evadeRadius = math.max(4, tonumber(cfg.ShotEvadeRadius) or 16)
                local evadeGoal = nil
                if cfg.ShotEvadeEnabled then
                    evadeGoal = computeZombieEvasionMove(char, hrp, hum, evadeRadius, followHRP)
                end

                local hasClearTargetInRange = (cfg.ShotAuraAiEnabled and aimPart ~= nil and predPos ~= nil)
                local shouldHaltToShoot = (cfg.ShotStopToShoot and hasClearTargetInRange and evadeGoal == nil)

                -- Tầng 1: Zombie áp sát -> Lùi/né ngang + nhảy kiểu Bunny Hop mặc định (chỉ nhảy khi chạm đất)
                if evadeGoal then
                    wasStoppedForCombat = false
                    stuckCheckOrigin = hrp.Position
                    stuckCheckAt = now
                    hum:MoveTo(evadeGoal)

                -- Tầng 2: Thấy zombie trong tầm bắn -> Dừng lại đứng yên bắn để giữ độ chuẩn xác ~90%
                elseif shouldHaltToShoot then
                    if not wasStoppedForCombat then
                        wasStoppedForCombat = true
                        pcall(function() hum:MoveTo(hrp.Position) end)
                    end
                    stuckCheckOrigin = hrp.Position
                    stuckCheckAt = now

                -- Tầng 3: Không còn zombie trong tầm ngắm -> Tìm đường về phía người chơi (Blockcast + Waypoint + Anchor khả thi)
                elseif followHRP then
                    wasStoppedForCombat = false
                    local thresholdDist = math.max(2, tonumber(cfg.ShotFollowDistance) or 50)
                    local distToPlayer = (hrp.Position - followHRP.Position).Magnitude

                    if distToPlayer > thresholdDist then
                        local goalAnchor = resolveReachableAnchorNearPlayer(char, followHRP, math.min(thresholdDist * 0.65, 8))

                        -- Chỉ kích hoạt lách thoát khi thật sự kẹt mép rào/cửa suốt 0.85s
                        if not stuckCheckOrigin or (now - stuckCheckAt) >= 0.85 then
                            if stuckCheckOrigin and (hrp.Position - stuckCheckOrigin).Magnitude < 1.8 then
                                unstuckSidestepDir = findUnstuckSidestepDir(char, hrp, goalAnchor)
                                unstuckUntil = now + 0.9
                                followWaypoints = nil
                                lastFollowPathComputeAt = 0
                                triggerGroundedJump(hum)
                            end
                            stuckCheckOrigin = hrp.Position
                            stuckCheckAt = now
                        end

                        if now < unstuckUntil and unstuckSidestepDir then
                            triggerGroundedJump(hum)
                            hum:MoveTo(hrp.Position + (unstuckSidestepDir * 6.0))
                        elseif hasClearWalkCorridor(char, hrp.Position, goalAnchor) then
                            followWaypoints = nil
                            checkLowFenceAheadAndJump(char, hrp, hum, goalAnchor)
                            hum:MoveTo(goalAnchor)
                        else
                            if (now - lastFollowPathComputeAt) >= 0.55 or not followWaypoints
                                or not followPathGoalPos or (followPathGoalPos - goalAnchor).Magnitude > 6 then
                                lastFollowPathComputeAt = now
                                followPathGoalPos = goalAnchor
                                followWpIndex = 2

                                local p = PathfindingService:CreatePath({
                                    AgentRadius = 2.4,
                                    AgentHeight = 5.2,
                                    AgentCanJump = true,
                                    WaypointSpacing = 4.0,
                                })
                                local ok = pcall(function() p:ComputeAsync(hrp.Position, goalAnchor) end)
                                if ok and p.Status == Enum.PathStatus.Success then
                                    followWaypoints = p:GetWaypoints()
                                else
                                    followWaypoints = nil
                                end
                                pcall(function() p:Destroy() end)
                            end

                            if followWaypoints and followWpIndex <= #followWaypoints then
                                local wp = followWaypoints[followWpIndex]
                                if wp.Action == Enum.PathWaypointAction.Jump then
                                    triggerGroundedJump(hum)
                                end
                                checkLowFenceAheadAndJump(char, hrp, hum, wp.Position)
                                hum:MoveTo(wp.Position)
                                local flatD = Vector3.new(hrp.Position.X - wp.Position.X, 0, hrp.Position.Z - wp.Position.Z).Magnitude
                                if flatD < 2.6 then
                                    followWpIndex = followWpIndex + 1
                                end
                            else
                                hum:MoveTo(goalAnchor)
                            end
                        end
                    else
                        stuckCheckOrigin = hrp.Position
                        stuckCheckAt = now
                    end
                else
                    wasStoppedForCombat = false
                    stuckCheckOrigin = nil
                end

                if hasClearTargetInRange then
                    local equippedTool = char:FindFirstChildOfClass("Tool")
                    if equippedTool and not isMeleeWeapon(equippedTool) and Camera then
                        local camLook = Camera.CFrame.LookVector
                        local toAim = (predPos - Camera.CFrame.Position)
                        if toAim.Magnitude > 0.1 then
                            local aimDot = camLook:Dot(toAim.Unit)
                            local isMoving = (hum.MoveDirection.Magnitude > 0.08) or (hrp.AssemblyLinearVelocity.Magnitude > 2.5)
                            local requiredDot = isBurrowSpawn and 0.945 or (isMoving and 0.988 or 0.962)
                            local minFireInterval = isMoving and 0.14 or 0.09

                            if aimDot >= requiredDot and (os.clock() - lastShotAuraFireAt) >= minFireInterval then
                                lastShotAuraFireAt = os.clock()
                                triggerHighAccuracyGunShot(equippedTool)
                            end
                        end
                    end
                end
            end
        else
            wasStoppedForCombat = false
            stuckCheckOrigin = nil
        end
        task.wait(0.04)
    end
end)


end)()

-- ============================================================================
-- MỤC FUN: TẠO PART SPEED (Q/R, ON/OFF TẠO, TẠO NHANH, 3 TẤM KÍNH, ẨN, DANH SÁCH LƯU)
-- ============================================================================
if funUIOk then
local _ = (function()
    local f = workspace:FindFirstChild("SAR_FunSpeedParts")
    if f then pcall(function() f:Destroy() end) end
    f = Instance.new("Folder")
    f.Name = "SAR_FunSpeedParts"
    f.Parent = workspace
    FunMod.Folder = f
    FunMod.Mouse = LocalPlayer:GetMouse()

    local function findById(id)
        if not id then return nil, nil end
        for idx, e in ipairs(FunMod.Items) do
            if e.id == id then return e, idx end
        end
        return nil, nil
    end

    local function findByPart(hitPart)
        if not hitPart then return nil end
        for _, e in ipairs(FunMod.Items) do
            if e.floorPart == hitPart or e.headMarker == hitPart or e.tailMarker == hitPart then
                return e
            end
            if e.enclosureParts then
                for _, ep in ipairs(e.enclosureParts) do
                    if ep == hitPart then return e end
                end
            end
        end
        return nil
    end

    local function headTail(e)
        local halfL = e.length * 0.5
        return e.cf:PointToWorldSpace(Vector3.new(0, e.thickness * 0.5, -halfL)),
               e.cf:PointToWorldSpace(Vector3.new(0, e.thickness * 0.5, halfL))
    end

    local function makeMarker(txt, col)
        local p = Instance.new("Part")
        p.Size = Vector3.new(1.4, 1.4, 1.4)
        p.Shape = Enum.PartType.Ball
        p.Anchored = true
        p.CanCollide = false
        p.CanTouch = false
        p.CanQuery = false
        p.Material = Enum.Material.Neon
        p.Color = col
        p.Parent = FunMod.Folder

        local bb = Instance.new("BillboardGui")
        bb.Size = UDim2.new(0, 72, 0, 22)
        bb.StudsOffset = Vector3.new(0, 1.5, 0)
        bb.AlwaysOnTop = true
        bb.Parent = p

        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.new(1, 0, 1, 0)
        lbl.BackgroundTransparency = 1
        lbl.Text = txt
        lbl.TextColor3 = col
        lbl.TextStrokeTransparency = 0.25
        lbl.Font = Enum.Font.GothamBlack
        lbl.TextSize = 12
        lbl.Parent = bb
        return p
    end

    local function snapNearby(e, cursorPos)
        if not FunMod.AutoSnapJoints or not e then return nil end
        local thresh = math.max(12.0, e.width * 1.25)
        local h1, t1 = headTail(e)
        local refPos = cursorPos or e.cf.Position
        local best, bestD = nil, thresh

        for _, other in ipairs(FunMod.Items) do
            if other.id ~= e.id and other.floorPart and other.floorPart.Parent then
                local h2, t2 = headTail(other)
                -- Ưu tiên khớp vào Đầu A (h2) của tấm cũ khi trỏ chuột hoặc đuôi B lại gần
                local dHead = math.min((t1 - h2).Magnitude, (refPos - h2).Magnitude)
                if dHead < bestD then
                    bestD = dHead
                    best = { m = "th", target = other, a = h2 }
                end
                -- Khớp vào Đuôi B (t2) của tấm cũ khi trỏ chuột hoặc đầu A lại gần
                local dTail = math.min((h1 - t2).Magnitude, (refPos - t2).Magnitude)
                if dTail < bestD then
                    bestD = dTail
                    best = { m = "ht", target = other, a = t2 }
                end
            end
        end

        if best then
            local rot = e.cf.Rotation
            local dir2 = Vector3.new(rot.LookVector.X, 0, rot.LookVector.Z)
            dir2 = (dir2.Magnitude > 0.01) and dir2.Unit or Vector3.new(0, 0, -1)

            local otherRot = best.target.cf.Rotation
            local dir1 = Vector3.new(otherRot.LookVector.X, 0, otherRot.LookVector.Z)
            dir1 = (dir1.Magnitude > 0.01) and dir1.Unit or Vector3.new(0, 0, -1)

            local halfL = e.length * 0.5
            local yB = best.target.cf.Position.Y
            local dot = dir1:Dot(dir2)
            local anchor = Vector3.new(best.a.X, yB, best.a.Z)

            if math.abs(dot) < 0.35 then
                -- Góc vuông 90°: căn mép khít chữ L không đè lên nhau
                if best.m == "th" then
                    local pos = anchor + dir1 * (e.width * 0.5) + dir2 * (halfL - best.target.width * 0.5)
                    e.cf = CFrame.new(pos) * rot
                    e.snappedTo = "Khớp góc 90° -> A " .. best.target.name
                else
                    local pos = anchor - dir1 * (e.width * 0.5) - dir2 * (halfL - best.target.width * 0.5)
                    e.cf = CFrame.new(pos) * rot
                    e.snappedTo = "Khớp góc 90° -> B " .. best.target.name
                end
            else
                -- Thẳng hàng: nối khít B -> A hoặc A -> B không chồng đè
                if best.m == "th" then
                    e.cf = CFrame.new(anchor + dir2 * halfL) * rot
                    e.snappedTo = "Khớp B->A " .. best.target.name
                else
                    e.cf = CFrame.new(anchor - dir2 * halfL) * rot
                    e.snappedTo = "Khớp A->B " .. best.target.name
                end
            end
            return e.snappedTo
        end
        e.snappedTo = nil
        return nil
    end

    local function applyEntry(e)
        if not e or not e.floorPart or not e.floorPart.Parent then return end
        local hid = FunMod.HideAll
        local sel = (FunMod.SelectedId == e.id)
        local p = e.floorPart
        p.Size = Vector3.new(e.width, e.thickness, e.length)
        p.CFrame = e.cf * CFrame.new(0, e.thickness * 0.5, 0)

        if hid then
            p.Transparency = 1; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false
            p.AssemblyLinearVelocity = Vector3.zero
        else
            p.Transparency = 0.15; p.CanCollide = true; p.CanTouch = true; p.CanQuery = true
            p.Color = sel and Color3.fromRGB(56, 189, 248) or Color3.fromRGB(14, 165, 233)
            p.AssemblyLinearVelocity = p.CFrame.LookVector * e.speed
        end

        if e.selBox then
            e.selBox.Visible = not hid
            e.selBox.Color3 = sel and Color3.fromRGB(250, 204, 21) or Color3.fromRGB(125, 211, 252)
            e.selBox.LineThickness = sel and 0.06 or 0.03
        end
        if e.surfaceGui then e.surfaceGui.Enabled = not hid end
        if e.arrowLabel then
            e.arrowLabel.Text = string.format("B (ĐUÔI)  ▲  %s [%d st/s]  ▲  A (ĐẦU)", e.name, e.speed)
        end

        local hPos, tPos = headTail(e)
        if not e.headMarker or not e.headMarker.Parent then e.headMarker = makeMarker("A (ĐẦU)", Color3.fromRGB(74, 222, 128)) end
        if not e.tailMarker or not e.tailMarker.Parent then e.tailMarker = makeMarker("B (ĐUÔI)", Color3.fromRGB(251, 146, 60)) end
        e.headMarker.CFrame = CFrame.new(hPos + Vector3.new(0, 0.5, 0))
        e.tailMarker.CFrame = CFrame.new(tPos + Vector3.new(0, 0.5, 0))
        e.headMarker.Transparency = hid and 1 or 0.1
        e.tailMarker.Transparency = hid and 1 or 0.1
        for _, m in ipairs({ e.headMarker, e.tailMarker }) do
            for _, d in ipairs(m:GetDescendants()) do
                if d:IsA("BillboardGui") then d.Enabled = not hid end
            end
        end

        if e.enclosureParts then
            for _, gp in ipairs(e.enclosureParts) do
                if gp and gp.Parent then pcall(function() gp:Destroy() end) end
            end
            e.enclosureParts = {}
        end

        if e.hasEnclosure then
            local wt, h = 0.45, e.wallHeight
            local hw = e.width * 0.5 + wt * 0.5
            local halfL = e.length * 0.5
            local bY = e.thickness

            local function clipSegToBox2D(x0, z0, x1, z1, bx, bz)
                local dx, dz = x1 - x0, z1 - z0
                local t0, t1 = 0, 1
                local checks = {
                    { -dx, x0 + bx },
                    {  dx, bx - x0 },
                    { -dz, z0 + bz },
                    {  dz, bz - z0 },
                }
                for _, c in ipairs(checks) do
                    local pC, qC = c[1], c[2]
                    if math.abs(pC) < 1e-6 then
                        if qC < 0 then return nil end
                    else
                        local r = qC / pC
                        if pC < 0 then
                            if r > t1 then return nil end
                            if r > t0 then t0 = r end
                        else
                            if r < t0 then return nil end
                            if r < t1 then t1 = r end
                        end
                    end
                end
                if t0 <= t1 then return t0, t1 end
                return nil
            end

            local function subtractSegInterval(list, cutA, cutB)
                local out = {}
                for _, iv in ipairs(list) do
                    local a, b = iv[1], iv[2]
                    if cutB <= a or cutA >= b then
                        table.insert(out, { a, b })
                    else
                        if cutA > a + 0.18 then table.insert(out, { a, cutA }) end
                        if cutB < b - 0.18 then table.insert(out, { cutB, b }) end
                    end
                end
                return out
            end

            local function spawnGlassPart(sizeVec, cfVal, isRoof)
                local gp = Instance.new("Part")
                gp.Anchored = true
                gp.Material = Enum.Material.ForceField
                gp.Size = sizeVec
                gp.CFrame = cfVal
                if hid then
                    gp.Transparency = 1
                    gp.CanCollide = false
                    gp.CanTouch = false
                    gp.CanQuery = false
                else
                    gp.Transparency = isRoof and 0.82 or 0.65
                    gp.CanCollide = true
                    gp.CanTouch = false
                    gp.CanQuery = false
                    gp.Color = sel and Color3.fromRGB(250, 204, 21) or Color3.fromRGB(56, 189, 248)
                end
                gp.Parent = FunMod.Folder
                table.insert(e.enclosureParts, gp)
            end

            -- Tự động cắt khe hở trên 2 tấm kính cạnh khi giao/nối với bất kỳ Part nào khác (góc 90°, vòng tròn, ngã ba...)
            local hasTailCornerCut = false
            for _, sideX in ipairs({ -hw, hw }) do
                local w0 = e.cf:PointToWorldSpace(Vector3.new(sideX, 0, -halfL))
                local w1 = e.cf:PointToWorldSpace(Vector3.new(sideX, 0,  halfL))
                local intervals = { { -halfL, halfL } }

                for _, other in ipairs(FunMod.Items) do
                    if other.id ~= e.id and other.floorPart and other.floorPart.Parent then
                        if math.abs(other.cf.Position.Y - e.cf.Position.Y) <= math.max(h, other.wallHeight or h) + 2.0 then
                            local o0 = other.cf:PointToObjectSpace(w0)
                            local o1 = other.cf:PointToObjectSpace(w1)
                            local bx = other.width * 0.5 + 0.05
                            local bz = other.length * 0.5 + wt + 0.85
                            local t0, t1 = clipSegToBox2D(o0.X, o0.Z, o1.X, o1.Z, bx, bz)
                            if t0 and t1 then
                                local cutA = -halfL + t0 * e.length
                                local cutB = -halfL + t1 * e.length
                                if cutB >= halfL - 0.5 then
                                    hasTailCornerCut = true
                                end
                                intervals = subtractSegInterval(intervals, cutA, cutB)
                            end
                        end
                    end
                end

                for _, iv in ipairs(intervals) do
                    local segLen = iv[2] - iv[1]
                    if segLen >= 0.25 then
                        local segMidZ = (iv[1] + iv[2]) * 0.5
                        spawnGlassPart(
                            Vector3.new(wt, h, segLen),
                            e.cf * CFrame.new(sideX, bY + h * 0.5, segMidZ),
                            false
                        )
                    end
                end
            end

            -- Nếu góc cua 90° nằm ở Đuôi B, tự đóng kín mép kính góc ngoài (nhưng vẫn tự cắt nếu có Part khác nối vào Đuôi B)
            if hasTailCornerCut then
                local tw0 = e.cf:PointToWorldSpace(Vector3.new(-e.width * 0.5, 0, halfL + wt * 0.5))
                local tw1 = e.cf:PointToWorldSpace(Vector3.new( e.width * 0.5, 0, halfL + wt * 0.5))
                local tIntervals = { { -e.width * 0.5, e.width * 0.5 } }

                for _, other in ipairs(FunMod.Items) do
                    if other.id ~= e.id and other.floorPart and other.floorPart.Parent then
                        if math.abs(other.cf.Position.Y - e.cf.Position.Y) <= math.max(h, other.wallHeight or h) + 2.0 then
                            local o0 = other.cf:PointToObjectSpace(tw0)
                            local o1 = other.cf:PointToObjectSpace(tw1)
                            local bx = other.width * 0.5 + 0.05
                            local bz = other.length * 0.5 + wt + 0.85
                            local t0, t1 = clipSegToBox2D(o0.X, o0.Z, o1.X, o1.Z, bx, bz)
                            if t0 and t1 then
                                local cutA = -e.width * 0.5 + t0 * e.width
                                local cutB = -e.width * 0.5 + t1 * e.width
                                tIntervals = subtractSegInterval(tIntervals, cutA, cutB)
                            end
                        end
                    end
                end

                for _, iv in ipairs(tIntervals) do
                    local segW = iv[2] - iv[1]
                    if segW >= 0.25 then
                        local segMidX = (iv[1] + iv[2]) * 0.5
                        spawnGlassPart(
                            Vector3.new(segW + wt * 2, h, wt),
                            e.cf * CFrame.new(segMidX, bY + h * 0.5, halfL + wt * 0.5),
                            false
                        )
                    end
                end
            end

            -- Tấm kính trần phía trên
            spawnGlassPart(
                Vector3.new(e.width + wt * 2, wt, e.length),
                e.cf * CFrame.new(0, bY + h + wt * 0.5, 0),
                true
            )
        end
    end

    local function refreshAll()
        for _, e in ipairs(FunMod.Items) do applyEntry(e) end
    end

    local function syncUI()
        if FunMod.CanCreatePart then
            FunMod.ToggleCanCreateBtn.Text = "Tạo Part: ON"
            FunMod.ToggleCanCreateBtn.BackgroundColor3 = Color3.fromRGB(22, 163, 74)
        else
            FunMod.ToggleCanCreateBtn.Text = "Tạo Part: OFF (Khóa Q/R & Click)"
            FunMod.ToggleCanCreateBtn.BackgroundColor3 = Color3.fromRGB(185, 28, 28)
        end
        if not FunMod.CanCreatePart then
            FunMod.QuickKeyQBtn.Text = "Chế độ tạo [Q]: BỊ KHÓA"
            FunMod.QuickKeyQBtn.BackgroundColor3 = Color3.fromRGB(71, 85, 105)
        elseif FunMod.CreateModeActive then
            FunMod.QuickKeyQBtn.Text = "Chế độ tạo [Q]: ĐANG BẬT"
            FunMod.QuickKeyQBtn.BackgroundColor3 = Color3.fromRGB(14, 165, 233)
        else
            FunMod.QuickKeyQBtn.Text = "Chế độ tạo [Q]: TẮT"
            FunMod.QuickKeyQBtn.BackgroundColor3 = Color3.fromRGB(2, 132, 199)
        end
        local sel = findById(FunMod.SelectedId)
        local deg = FunMod.CreateModeActive and FunMod.YawDeg or (sel and (sel.yawDeg or FunMod.YawDeg) or FunMod.YawDeg)
        FunMod.RotateRBtn.Text = string.format("Xoay góc [R]: %d°  |  Mặc định dài cố định: %.1f st", deg, FunMod.DefaultPartLength)
        FunMod.QuickLenValLbl.Text = string.format("Dài khối tạo nhanh: %.1f st", FunMod.QuickPartLength)
        if FunMod.SyncThick then FunMod.SyncThick() end
        if FunMod.SyncWidth then FunMod.SyncWidth() end
        if FunMod.SyncHeight then FunMod.SyncHeight() end
        if FunMod.SyncSpeed then FunMod.SyncSpeed() end
    end

    local rebuildList
    local function deleteEntry(id)
        local e, idx = findById(id)
        if not e then return end
        for _, pt in ipairs({ e.floorPart, e.headMarker, e.tailMarker }) do
            if pt and pt.Parent then pcall(function() pt:Destroy() end) end
        end
        if e.enclosureParts then
            for _, gp in ipairs(e.enclosureParts) do
                if gp and gp.Parent then pcall(function() gp:Destroy() end) end
            end
        end
        table.remove(FunMod.Items, idx)
        if FunMod.SelectedId == id then
            FunMod.SelectedId = (#FunMod.Items > 0) and FunMod.Items[#FunMod.Items].id or nil
        end
        refreshAll()
        if rebuildList then rebuildList() end
    end

    rebuildList = function()
        if not FunMod.SavedScroll then return end
        for _, ch in ipairs(FunMod.SavedScroll:GetChildren()) do
            if ch:IsA("Frame") or ch:IsA("TextLabel") then ch:Destroy() end
        end
        if #FunMod.Items == 0 then
            local em = Instance.new("TextLabel")
            em.Size = UDim2.new(1, -6, 0, 28); em.BackgroundTransparency = 1
            em.Text = "Chưa có Part nào — bấm [Q] rồi click map để tạo (dài 20.0 st)!"
            em.TextColor3 = Color3.fromRGB(148, 163, 184); em.Font = Enum.Font.Gotham; em.TextSize = 11
            em.Parent = FunMod.SavedScroll
            return
        end
        for _, e in ipairs(FunMod.Items) do
            local isSel = (FunMod.SelectedId == e.id)
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -4, 0, 28)
            row.BackgroundColor3 = isSel and Color3.fromRGB(37, 99, 235) or Color3.fromRGB(20, 36, 72)
            row.Parent = FunMod.SavedScroll
            Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

            local bSel = Instance.new("TextButton")
            bSel.Size = UDim2.new(1, -64, 1, 0); bSel.Position = UDim2.new(0, 8, 0, 0); bSel.BackgroundTransparency = 1
            bSel.Text = string.format("%s%s | Dài %.1f | Rộng %.0f | %d st/s%s",
                isSel and "★ " or "", e.name, e.length, e.width, e.speed, e.snappedTo and (" [" .. e.snappedTo .. "]") or "")
            bSel.TextColor3 = Color3.fromRGB(240, 249, 255)
            bSel.Font = isSel and Enum.Font.GothamBold or Enum.Font.GothamSemibold
            bSel.TextSize = 11; bSel.TextXAlignment = Enum.TextXAlignment.Left; bSel.Parent = row

            bSel.MouseButton1Click:Connect(function()
                FunMod.SelectedId = e.id
                refreshAll(); syncUI(); rebuildList()
            end)

            local bDel = Instance.new("TextButton")
            bDel.Size = UDim2.new(0, 52, 0, 22); bDel.Position = UDim2.new(1, -56, 0.5, -11)
            bDel.BackgroundColor3 = Color3.fromRGB(220, 38, 38); bDel.Text = "Xóa"
            bDel.TextColor3 = Color3.fromRGB(255, 255, 255); bDel.Font = Enum.Font.GothamBold; bDel.TextSize = 11
            bDel.Parent = row; Instance.new("UICorner", bDel).CornerRadius = UDim.new(0, 5)
            bDel.MouseButton1Click:Connect(function()
                deleteEntry(e.id); syncUI()
            end)
        end
    end

    getgenv().SAR_FunSetProp = function(k, v)
        local sel = findById(FunMod.SelectedId)
        if sel then sel[k] = v; refreshAll() end
    end
    getgenv().SAR_FunRefreshSavedUI = rebuildList
    getgenv().SAR_FunCleanup = function()
        for _, g in ipairs({ FunMod.GhostPart, FunMod.GhostHead, FunMod.GhostTail }) do
            if g and g.Parent then pcall(function() g:Destroy() end) end
        end
        if FunMod.Folder and FunMod.Folder.Parent then pcall(function() FunMod.Folder:Destroy() end) end
    end

    local function clearGhost()
        for _, g in ipairs({ FunMod.GhostPart, FunMod.GhostHead, FunMod.GhostTail }) do
            if g and g.Parent then pcall(function() g:Destroy() end) end
        end
        FunMod.GhostPart, FunMod.GhostHead, FunMod.GhostTail = nil, nil, nil
    end

    local function rayWorld(ray)
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        local ex = { FunMod.Folder, ESPHolderFolder, ZoneVisualsFolder }
        for _, g in ipairs({ FunMod.GhostPart, FunMod.GhostHead, FunMod.GhostTail }) do if g then table.insert(ex, g) end end
        if LocalPlayer.Character then table.insert(ex, LocalPlayer.Character) end
        rp.FilterDescendantsInstances = ex
        local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, rp)
        if hit then return hit.Position end
        return FunMod.Mouse and FunMod.Mouse.Hit and FunMod.Mouse.Hit.Position or nil
    end

    local function createPartAt(wp, lenOverride)
        if not FunMod.CanCreatePart then return nil end
        local id = FunMod.NextIndex; FunMod.NextIndex = FunMod.NextIndex + 1
        local name = "Part #" .. tostring(id)
        local floor = Instance.new("Part")
        floor.Name = "SAR_Fun_" .. name; floor.Anchored = true; floor.Material = Enum.Material.SmoothPlastic
        floor.Color = Color3.fromRGB(14, 165, 233); floor.Parent = FunMod.Folder

        local sel = Instance.new("SelectionBox"); sel.Adornee = floor; sel.Parent = floor
        local sg = Instance.new("SurfaceGui"); sg.Face = Enum.NormalId.Top; sg.Parent = floor
        local arrow = Instance.new("TextLabel"); arrow.Size = UDim2.new(1, 0, 1, 0); arrow.BackgroundTransparency = 1
        arrow.TextColor3 = Color3.fromRGB(255, 255, 255); arrow.Font = Enum.Font.GothamBlack; arrow.TextScaled = true; arrow.Parent = sg

        local e = {
            id = id, name = name,
            cf = CFrame.new(wp.X, wp.Y, wp.Z) * CFrame.Angles(0, math.rad(FunMod.YawDeg), 0),
            yawDeg = FunMod.YawDeg, length = lenOverride or FunMod.DefaultPartLength,
            width = FunMod.PartWidth, thickness = FunMod.PartThickness,
            wallHeight = FunMod.WallHeight, speed = FunMod.PartSpeed,
            hasEnclosure = FunMod.AddGlassEnclosure, floorPart = floor,
            selBox = sel, surfaceGui = sg, arrowLabel = arrow, enclosureParts = {},
        }
        table.insert(FunMod.Items, e)
        FunMod.SelectedId = id
        local snapMsg = snapNearby(e, wp)
        refreshAll(); rebuildList(); syncUI()
        return e, snapMsg
    end

    local function toggleQ()
        if not FunMod.CanCreatePart then
            FunMod.StatusLbl.Text = "Tạo Part đang OFF — bật 'Tạo Part: ON' để dùng phím Q/R!"
            return
        end
        FunMod.CreateModeActive = not FunMod.CreateModeActive
        if not FunMod.CreateModeActive then clearGhost() end
        syncUI()
        FunMod.StatusLbl.Text = FunMod.CreateModeActive and "ĐÃ BẬT TẠO PART [Q]: Click map để đặt (dài 20.0 st), bấm R xoay!" or "ĐÃ TẮT CHẾ ĐỘ TẠO PART [Q]."
    end

    local function rotateR()
        if not FunMod.CanCreatePart then
            FunMod.StatusLbl.Text = "Tạo Part đang OFF — không thể dùng phím R!"
            return
        end
        -- Nếu đang bật chế độ tạo [Q]: chỉ xoay tấm Ghost chuẩn bị đặt, KHÔNG xoay tấm đã đặt trước đó
        if FunMod.CreateModeActive then
            FunMod.YawDeg = (FunMod.YawDeg + FunMod.RotateStepDeg) % 360
            syncUI()
            FunMod.StatusLbl.Text = string.format("Đã xoay hướng đặt mới [R]: %d° (tấm cũ giữ nguyên)", FunMod.YawDeg)
            return
        end
        -- Nếu đã tắt chế độ tạo [Q]: xoay tấm đang được chọn trong danh sách
        FunMod.YawDeg = (FunMod.YawDeg + FunMod.RotateStepDeg) % 360
        local sel = findById(FunMod.SelectedId)
        if sel then
            sel.yawDeg = (sel.yawDeg + FunMod.RotateStepDeg) % 360
            sel.cf = CFrame.new(sel.cf.Position) * CFrame.Angles(0, math.rad(sel.yawDeg), 0)
            snapNearby(sel); refreshAll()
        end
        syncUI()
    end

    FunMod.ToggleCanCreateBtn.MouseButton1Click:Connect(function()
        FunMod.CanCreatePart = not FunMod.CanCreatePart
        if not FunMod.CanCreatePart then FunMod.CreateModeActive = false; clearGhost() end
        syncUI()
    end)
    FunMod.QuickKeyQBtn.MouseButton1Click:Connect(toggleQ)
    FunMod.RotateRBtn.MouseButton1Click:Connect(rotateR)
    FunMod.QMinusBtn.MouseButton1Click:Connect(function() FunMod.QuickPartLength = math.max(5, FunMod.QuickPartLength - 5); syncUI() end)
    FunMod.QPlusBtn.MouseButton1Click:Connect(function() FunMod.QuickPartLength = math.min(200, FunMod.QuickPartLength + 5); syncUI() end)
    FunMod.QuickSpawnBtn.MouseButton1Click:Connect(function()
        if not FunMod.CanCreatePart then return end
        local _, hrp = getCharacter()
        if not hrp then return end
        local fl = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
        fl = (fl.Magnitude > 0.05) and fl.Unit or Vector3.new(0, 0, -1)
        createPartAt(Vector3.new(hrp.Position.X, hrp.Position.Y - 2.9, hrp.Position.Z) + fl * (FunMod.QuickPartLength * 0.5 + 3), FunMod.QuickPartLength)
    end)
    FunMod.GlassToggleBtn.MouseButton1Click:Connect(function()
        FunMod.AddGlassEnclosure = not FunMod.AddGlassEnclosure
        FunMod.GlassToggleBtn.Text = FunMod.AddGlassEnclosure and "3 Tấm kính/tường (Tất cả Part): ĐANG BẬT" or "3 Tấm kính/tường (Tất cả Part): ĐANG TẮT"
        for _, entry in ipairs(FunMod.Items) do
            entry.hasEnclosure = FunMod.AddGlassEnclosure
        end
        refreshAll()
    end)
    FunMod.HideAllFunBtn.MouseButton1Click:Connect(function()
        FunMod.HideAll = not FunMod.HideAll
        if FunMod.HideAll then clearGhost() end
        FunMod.HideAllFunBtn.Text = FunMod.HideAll and "Ẩn toàn bộ băng chuyền như không tồn tại: ĐANG BẬT" or "Ẩn toàn bộ băng chuyền như không tồn tại: TẮT"
        refreshAll()
    end)
    FunMod.ClearAllFunBtn.MouseButton1Click:Connect(function()
        while #FunMod.Items > 0 do deleteEntry(FunMod.Items[#FunMod.Items].id) end
        syncUI()
    end)

    table.insert(Connections, UserInputService.InputBegan:Connect(function(input, gp)
        if not Running or gp or listeningBind then return end
        if input.KeyCode == Enum.KeyCode.Q then toggleQ(); return end
        if input.KeyCode == Enum.KeyCode.R then rotateR(); return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 and Camera then
            local mPos = UserInputService:GetMouseLocation()
            local ray = Camera:ViewportPointToRay(mPos.X, mPos.Y)
            local inc = RaycastParams.new(); inc.FilterType = Enum.RaycastFilterType.Include; inc.FilterDescendantsInstances = { FunMod.Folder }
            local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, inc)
            if hit and hit.Instance then
                local clicked = findByPart(hit.Instance)
                if clicked then
                    FunMod.SelectedId = clicked.id
                    ScreenGui.Enabled = true
                    setActiveTab("Fun")
                    refreshAll(); syncUI(); rebuildList()
                    return
                end
            end
            if FunMod.CanCreatePart and FunMod.CreateModeActive and not FunMod.HideAll then
                local wp = rayWorld(ray)
                if wp then createPartAt(wp, FunMod.DefaultPartLength) end
            end
        end
    end))

    table.insert(Connections, RunService.Heartbeat:Connect(function()
        if not Running then return end
        if FunMod.CanCreatePart and FunMod.CreateModeActive and not FunMod.HideAll and Camera then
            local mPos = UserInputService:GetMouseLocation()
            local wp = rayWorld(Camera:ViewportPointToRay(mPos.X, mPos.Y))
            if wp then
                if not FunMod.GhostPart then
                    FunMod.GhostPart = Instance.new("Part"); FunMod.GhostPart.Anchored = true; FunMod.GhostPart.CanCollide = false; FunMod.GhostPart.CanTouch = false; FunMod.GhostPart.CanQuery = false
                    FunMod.GhostPart.Material = Enum.Material.Neon; FunMod.GhostPart.Color = Color3.fromRGB(56, 189, 248); FunMod.GhostPart.Transparency = 0.55; FunMod.GhostPart.Parent = FunMod.Folder
                end
                if not FunMod.GhostHead then FunMod.GhostHead = makeMarker("A (ĐẦU)", Color3.fromRGB(74, 222, 128)) end
                if not FunMod.GhostTail then FunMod.GhostTail = makeMarker("B (ĐUÔI)", Color3.fromRGB(251, 146, 60)) end
                local tmp = { id = -1, cf = CFrame.new(wp.X, wp.Y, wp.Z) * CFrame.Angles(0, math.rad(FunMod.YawDeg), 0), length = FunMod.DefaultPartLength, width = FunMod.PartWidth, thickness = FunMod.PartThickness }
                local snapped = snapNearby(tmp, wp)
                FunMod.GhostPart.Color = snapped and Color3.fromRGB(74, 222, 128) or Color3.fromRGB(56, 189, 248)
                FunMod.GhostPart.Size = Vector3.new(tmp.width, math.max(0.25, tmp.thickness), tmp.length)
                FunMod.GhostPart.CFrame = tmp.cf * CFrame.new(0, tmp.thickness * 0.5, 0)
                local hP, tP = headTail(tmp)
                FunMod.GhostHead.CFrame = CFrame.new(hP + Vector3.new(0, 0.5, 0))
                FunMod.GhostTail.CFrame = CFrame.new(tP + Vector3.new(0, 0.5, 0))
            else
                clearGhost()
            end
        else
            clearGhost()
        end

        if FunMod.HideAll or #FunMod.Items == 0 then return end
        local _, hrp, hum = getCharacter()
        DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")

        for _, e in ipairs(FunMod.Items) do
            local p = e.floorPart
            if p and p.Parent then
                local dir = p.CFrame.LookVector
                p.AssemblyLinearVelocity = dir * e.speed
                if hrp and hum and hum.Health > 0 then
                    local rel = p.CFrame:PointToObjectSpace(hrp.Position)
                    if math.abs(rel.X) <= (p.Size.X * 0.5 + 1.0) and math.abs(rel.Z) <= (p.Size.Z * 0.5 + 1.0) then
                        local dy = rel.Y - (p.Size.Y * 0.5)
                        if dy >= -1.0 and dy <= (e.wallHeight + 3.0) then
                            local fd = Vector3.new(dir.X, 0, dir.Z)
                            if fd.Magnitude > 0.01 then
                                fd = fd.Unit; hum:Move(fd, false)
                                hrp.AssemblyLinearVelocity = Vector3.new(fd.X * e.speed, hrp.AssemblyLinearVelocity.Y, fd.Z * e.speed)
                            end
                        end
                    end
                end
                if DroppedItemsFolder then
                    for _, item in ipairs(DroppedItemsFolder:GetChildren()) do
                        local ip = item:IsA("BasePart") and item or item:FindFirstChildWhichIsA("BasePart", true)
                        if ip and not ip.Anchored then
                            local rel = p.CFrame:PointToObjectSpace(ip.Position)
                            if math.abs(rel.X) <= (p.Size.X * 0.5 + 0.8) and math.abs(rel.Z) <= (p.Size.Z * 0.5 + 0.8) then
                                local dy = rel.Y - (p.Size.Y * 0.5)
                                if dy >= -0.8 and dy <= (e.wallHeight + 1.5) then
                                    pcall(function() if typeof(ip.SetNetworkOwner) == "function" then ip:SetNetworkOwner(LocalPlayer) end end)
                                    local v = dir * e.speed
                                    ip.AssemblyLinearVelocity = Vector3.new(v.X, math.max(ip.AssemblyLinearVelocity.Y, -2.0), v.Z)
                                end
                            end
                        end
                    end
                end
            end
        end
    end))

    rebuildList()
    syncUI()
end)()
end
-- // DỌN DẸP //
local function cleanup()
    Running = false
    if cfg.AutoSave then
        pcall(saveConfigNow)
    end
    pcall(function()
        if typeof(getgenv().SAR_RestoreReloadStats) == "function" then
            getgenv().SAR_RestoreReloadStats()
        end
        if typeof(getgenv().SAR_RestoreSwingStats) == "function" then
            getgenv().SAR_RestoreSwingStats()
        end
        resetMovementDefaults()
        applyFullbright(false)
        applyRemoveFog(false)
        clearAllESP()
        clearZoneVisualParts()
    end)
    for _, conn in ipairs(Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(Connections)
    if typeof(getgenv().SAR_FunCleanup) == "function" then pcall(getgenv().SAR_FunCleanup) end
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

print("[SAR Hub v53] Galaxy Dark UI Loaded for UserId: " .. tostring(LocalPlayer.UserId))
