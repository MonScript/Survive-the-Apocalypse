-- ============================================================================
-- SAR_Hub_v15.lua - Kill Aura + Auto Pickup + Mob ESP + Item ESP + Player + Misc + Auto Save Config
-- Game: Survive the Apocalypse
-- Phím tắt mặc định ẩn/hiện UI: RightShift (đổi được trong tab Misc)
-- Tự động lưu/tải cấu hình tại: workspace/SAR_Hub_Settings.json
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

local CONFIG_FILE = "SAR_Hub_Settings.json"
local canSaveFiles = (typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function")

-- // CẤU HÌNH MẶC ĐỊNH //
local DEFAULT_CONFIG = {
    -- Auto Save
    AutoSave = true,

    -- Kill Aura (Remote Swing + HitTargets)
    KillAura = false,
    TargetPriority = "Nearest", -- "Nearest" | "LowestHP"
    AutoEquip = true,
    WeaponName = "",
    ShowTargetIndicator = true,
    ExtendedRange = true,
    BaseRange = 20,
    SwingDelay = 0.15,
    MaxHitTargets = 24,         -- Giới hạn số quái gửi mỗi lần để tránh server/remote nghẽn khi có 100-200 quái
    BatchSize = 12,             -- Chia nhỏ danh sách quái thành từng lô nhỏ
    BatchInterval = 0.04,       -- Độ trễ nhỏ giữa các lô

    -- Auto Pickup
    AutoPickup = true,
    AllItems = true,            -- Bật = nhặt tất cả vật phẩm (bao gồm cả Pin & Gói pin / Battery Pack)
    LastLoot = false,           -- Bật = chỉ nhặt danh sách vật phẩm cuối game (bao gồm Pin & Battery Pack)
    PickupRadius = 25,
    PickupDelay = 0.2,
    UsePickUpRemote = true,
    UseBackpackRemote = true,
    UseTouch = true,
    UsePrompt = true,
    LastLootItems = {
        "Medkit",
        "Bandage",
        "Compound R",
        "Compound S",
        "Compound I",
        "Grenade",
        "Molotov",
        "Flashbang",
        "Tear Gas",
        "Battery",
        "Battery Pack",
        "Gói pin",
        "Pin",
    },
    Whitelist = {
        "AA-12",
        "Fuel",
        "Scrap",
        "Bloxiade",
        "Battery",
        "Battery Pack",
    },
    Blacklist = { "AC", "Airstrike", "Attack" },

    -- Mob ESP (Chams + Box + Text)
    MobESP = true,
    ESPChams = true,
    ESPBoxes = true,
    ESPNames = true,
    ESPHealth = true,
    ESPDistance = true,
    TextSize = 14,
    FillTransparency = 0.40,
    OutlineTransparency = 0.0,
    ESPMaxDistance = 400,

    -- Item ESP
    ItemESP = true,
    ItemChams = true,
    ItemFillTransparency = 0.40,
    ItemOutlineTransparency = 0.0,
    ItemShowDistance = true,
    ItemMaxDistance = 500,
    ItemCategories = {
        Gun = true,
        Melee = true,
        Medical = true,
        Armor = true,
        Food = true,
        Resources = true,
        Fuel = true,
        Abilities = true,
        Other = true,
    },

    -- Player Movement
    SpeedHack = false,
    WalkSpeed = 50,
    InfJump = false,
    NoClip = false,
    Fly = false,
    FlySpeed = 50,
    AutoSprint = false,
    BunnyHop = false,

    -- Misc Utilities
    AntiAFK = true,
    Fullbright = false,
    RemoveFog = false,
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

-- // HỆ THỐNG LƯU / TẢI SETTINGS VÀO WORKSPACE //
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
    return true, "Đã lưu workspace/" .. CONFIG_FILE
end

local function requestAutoSave()
    if not cfg.AutoSave or not canSaveFiles or savePending then return end
    savePending = true
    task.delay(0.4, function()
        savePending = false
        if Running and cfg.AutoSave then
            pcall(saveConfigNow)
        end
    end)
end

local function ensureBatteryEntriesInConfig()
    local required = { "Battery", "Battery Pack", "Gói pin", "Pin" }
    if type(cfg.LastLootItems) == "table" then
        local exists = {}
        for _, v in ipairs(cfg.LastLootItems) do
            exists[string.lower(tostring(v))] = true
        end
        for _, req in ipairs(required) do
            if not exists[string.lower(req)] then
                table.insert(cfg.LastLootItems, req)
            end
        end
    end
    if type(cfg.Whitelist) == "table" then
        local existsW = {}
        for _, v in ipairs(cfg.Whitelist) do
            existsW[string.lower(tostring(v))] = true
        end
        for _, req in ipairs({ "Battery", "Battery Pack" }) do
            if not existsW[string.lower(req)] then
                table.insert(cfg.Whitelist, req)
            end
        end
    end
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
                for subK, subV in pairs(v) do
                    cfg[k][subK] = subV
                end
            elseif type(v) == type(DEFAULT_CONFIG[k]) then
                cfg[k] = v
            end
        end
    end
    ensureBatteryEntriesInConfig()
    return true
end

local loadedSavedConfig = loadConfigFromFile()
ensureBatteryEntriesInConfig()

-- // DANH SÁCH PHÍM BIND ĐÓNG/MỞ MENU //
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

-- // BẢNG MÀU & TỪ KHÓA PHÂN LOẠI ITEM ESP //
local ITEM_CATEGORY_META = {
    Gun = {
        Color = Color3.fromRGB(255, 35, 35),
        Keywords = {
            "ak", "ar", "m4", "scar", "mp5", "uzi", "mac", "p90", "aa-12", "shotgun",
            "sniper", "awp", "barrett", "hunting rifle", "rifle", "pistol", "deagle",
            "glock", "revolver", "smg", "lmg", "gun", "ammo", "mag", "magazine",
            "bullet", "shell", "grenade", "rpg", "launcher"
        }
    },
    Melee = {
        Color = Color3.fromRGB(255, 130, 0),
        Keywords = {
            "scythe", "bat", "crowbar", "knife", "machete", "katana", "sword", "axe",
            "hatchet", "hammer", "pipe", "shovel", "dagger", "spear", "melee",
            "pan", "club", "wrench"
        }
    },
    Medical = {
        Color = Color3.fromRGB(0, 225, 70),
        Keywords = {
            "medkit", "bandage", "heal", "health", "first aid", "aid", "syringe",
            "painkiller", "pill", "antidote", "vaccine", "adrenaline", "blood", "medical"
        }
    },
    Armor = {
        Color = Color3.fromRGB(30, 110, 255),
        Keywords = {
            "armor", "vest", "helmet", "plate", "kevlar", "shield", "chestplate",
            "leggings", "boots", "gear", "tactical", "riot"
        }
    },
    Food = {
        Color = Color3.fromRGB(165, 240, 0),
        Keywords = {
            "bloxiade", "cola", "soda", "water", "juice", "drink", "food", "bread",
            "apple", "meat", "steak", "burger", "pizza", "can", "canned", "soup",
            "beans", "snack", "ration", "berry", "carrot"
        }
    },
    Resources = {
        Color = Color3.fromRGB(0, 210, 255),
        Keywords = {
            "scrap", "metal", "wood", "plank", "log", "stone", "rock", "iron",
            "steel", "copper", "cloth", "fabric", "wire", "tape", "part", "resource",
            "material", "gear", "bolt", "nail"
        }
    },
    Fuel = {
        Color = Color3.fromRGB(255, 215, 0),
        Keywords = {
            "fuel", "gas", "gasoline", "petrol", "diesel", "jerrycan", "oil",
            "battery", "battery pack", "pin", "gói pin", "cell",
            "kerosene", "propane", "butane", "ethanol", "biofuel", "jetfuel", "jet fuel",
            "canister", "tank", "drum", "barrel", "can"
        }
    },
    Abilities = {
        Color = Color3.fromRGB(175, 25, 255),
        Keywords = {
            "ability", "abilities", "skill", "potion", "serum", "mutagen", "orb",
            "crystal", "core", "rune", "scroll", "totem", "perk", "stim"
        }
    },
    Other = {
        Color = Color3.fromRGB(220, 225, 235),
        Keywords = {}
    }
}

local DynamicCategoryCache = {}

local function scanGameItemDatabase()
    local sources = { ReplicatedStorage, game:FindFirstChild("StarterPack") }
    for _, root in ipairs(sources) do
        if root then
            for _, desc in ipairs(root:GetDescendants()) do
                if desc:IsA("Tool") or desc:IsA("Model") or desc:IsA("Folder") or desc:IsA("ModuleScript") then
                    local n = string.lower(desc.Name)
                    if #n >= 2 and #n <= 40 then
                        for cat, meta in pairs(ITEM_CATEGORY_META) do
                            if cat ~= "Other" then
                                for _, kw in ipairs(meta.Keywords) do
                                    if string.find(n, kw, 1, true) then
                                        DynamicCategoryCache[n] = cat
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

task.spawn(function()
    pcall(scanGameItemDatabase)
end)

local function classifyItem(itemObj)
    local rawName = itemObj.Name
    local lowerName = string.lower(rawName)

    local attrCat = itemObj:GetAttribute("Category") or itemObj:GetAttribute("ItemType") or itemObj:GetAttribute("Type")
    if typeof(attrCat) == "string" then
        local lc = string.lower(attrCat)
        for cat in pairs(ITEM_CATEGORY_META) do
            if string.find(lc, string.lower(cat), 1, true) then
                return cat, ITEM_CATEGORY_META[cat].Color
            end
        end
    end

    local parentName = itemObj.Parent and string.lower(itemObj.Parent.Name) or ""
    if parentName ~= "" and parentName ~= "droppeditems" then
        for cat in pairs(ITEM_CATEGORY_META) do
            if cat ~= "Other" and string.find(parentName, string.lower(cat), 1, true) then
                return cat, ITEM_CATEGORY_META[cat].Color
            end
        end
    end

    for cat, meta in pairs(ITEM_CATEGORY_META) do
        if cat ~= "Other" then
            for _, kw in ipairs(meta.Keywords) do
                if string.find(lowerName, kw, 1, true) then
                    return cat, meta.Color
                end
            end
        end
    end

    if DynamicCategoryCache[lowerName] then
        local cat = DynamicCategoryCache[lowerName]
        return cat, ITEM_CATEGORY_META[cat].Color
    end

    return "Other", ITEM_CATEGORY_META.Other.Color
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

-- // DRAWING (TARGET INDICATOR + MOB ESP + ITEM ESP) //
local hasDrawing = (typeof(Drawing) == "table" or typeof(Drawing) == "function")
local Snapline, TargetCircle

if hasDrawing then
    Snapline = Drawing.new("Line")
    Snapline.Color = Color3.fromRGB(255, 60, 60)
    Snapline.Thickness = 1.5
    Snapline.Transparency = 1
    Snapline.Visible = false

    TargetCircle = Drawing.new("Circle")
    TargetCircle.Color = Color3.fromRGB(255, 60, 60)
    TargetCircle.Thickness = 1.5
    TargetCircle.Radius = 18
    TargetCircle.Filled = false
    TargetCircle.Transparency = 1
    TargetCircle.Visible = false
end

local ESPObjects = {}
local ItemESPObjects = {}

local function createESPVisuals(model)
    local highlight = Instance.new("Highlight")
    highlight.Name = "SAR_MobChams"
    highlight.Adornee = model
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillColor = Color3.fromRGB(255, 55, 55)
    highlight.OutlineColor = Color3.fromRGB(255, 195, 50)
    highlight.FillTransparency = cfg.FillTransparency
    highlight.OutlineTransparency = cfg.OutlineTransparency
    highlight.Enabled = false
    highlight.Parent = model

    local box, info
    if hasDrawing then
        box = Drawing.new("Square")
        box.Color = Color3.fromRGB(255, 195, 50)
        box.Thickness = 1.5
        box.Filled = false
        box.Transparency = 1
        box.Visible = false

        info = Drawing.new("Text")
        info.Color = Color3.fromRGB(255, 195, 50)
        info.Outline = true
        info.OutlineColor = Color3.fromRGB(0, 0, 0)
        info.Center = true
        info.Size = cfg.TextSize
        info.Transparency = 1
        info.Visible = false
    end

    return { Highlight = highlight, Box = box, Info = info }
end

local function removeESPForModel(model)
    local entry = ESPObjects[model]
    if entry then
        if entry.Highlight then pcall(function() entry.Highlight:Destroy() end) end
        if entry.Box then pcall(function() entry.Box:Remove() end) end
        if entry.Info then pcall(function() entry.Info:Remove() end) end
        ESPObjects[model] = nil
    end
end

local function clearAllMobESP()
    for model in pairs(ESPObjects) do
        removeESPForModel(model)
    end
end

local function createItemESPVisuals(item)
    local highlight = Instance.new("Highlight")
    highlight.Name = "SAR_ItemChams"
    highlight.Adornee = item
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.FillTransparency = cfg.ItemFillTransparency
    highlight.OutlineTransparency = cfg.ItemOutlineTransparency
    highlight.Enabled = false
    highlight.Parent = item

    local label
    if hasDrawing then
        label = Drawing.new("Text")
        label.Outline = true
        label.OutlineColor = Color3.fromRGB(0, 0, 0)
        label.Center = true
        label.Size = math.max(11, cfg.TextSize - 1)
        label.Transparency = 1
        label.Visible = false
    end

    return { Highlight = highlight, Label = label }
end

local function removeItemESP(item)
    local entry = ItemESPObjects[item]
    if entry then
        if entry.Highlight then pcall(function() entry.Highlight:Destroy() end) end
        if entry.Label then pcall(function() entry.Label:Remove() end) end
        ItemESPObjects[item] = nil
    end
end

local function clearAllItemESP()
    for item in pairs(ItemESPObjects) do
        removeItemESP(item)
    end
end

-- // LIỆT KÊ TẤT CẢ ITEM ĐƯỢC COI LÀ FUEL TRONG GAME //
local function listAllFuelItems()
    local found = {}
    local seen = {}
    local searchRoots = {
        workspace:FindFirstChild("DroppedItems"),
        ReplicatedStorage,
        game:FindFirstChild("StarterPack"),
        workspace,
    }

    local fuelMeta = ITEM_CATEGORY_META.Fuel
    local function matchesFuelName(name)
        local lower = string.lower(name)
        for _, kw in ipairs(fuelMeta.Keywords) do
            if string.find(lower, kw, 1, true) then
                return true, kw
            end
        end
        return false, nil
    end

    for _, root in ipairs(searchRoots) do
        if root then
            local targets = (root == workspace) and root:GetChildren() or root:GetDescendants()
            for _, obj in ipairs(targets) do
                if obj:IsA("Tool") or obj:IsA("Model") or obj:IsA("BasePart") or obj:IsA("Folder") or obj:IsA("ModuleScript") then
                    local okMatch, matchedKw = matchesFuelName(obj.Name)
                    if okMatch and not seen[obj.Name] then
                        seen[obj.Name] = true
                        table.insert(found, string.format("- %s [khớp: %s] (%s)", obj.Name, matchedKw, obj:GetFullName()))
                    end
                end
            end
        end
    end

    table.sort(found)
    local report = {
        "=== DANH SACH ITEM DUOC COI LA FUEL ===",
        "Tu khoa Fuel: " .. table.concat(fuelMeta.Keywords, ", "),
        "Tong so item quet thay: " .. tostring(#found),
        "",
    }
    for _, line in ipairs(found) do
        table.insert(report, line)
    end

    local textOut = table.concat(report, "\n")
    print(textOut)
    if typeof(writefile) == "function" then
        pcall(writefile, "SAR_Fuel_Items.txt", textOut)
    end
    return found
end

getgenv().SAR_ListFuelItems = listAllFuelItems

-- // HÀM HỖ TRỢ //
local function getCharacter()
    local char = LocalPlayer.Character
    if not char then return nil, nil, nil end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    return char, hrp, hum
end

local function isInList(name, list)
    local lower = string.lower(name)
    for _, v in ipairs(list) do
        if string.find(lower, string.lower(v), 1, true) then
            return true
        end
    end
    return false
end

local function isBatteryLikeItem(itemName)
    local lower = string.lower(itemName or "")
    return string.find(lower, "battery", 1, true) ~= nil
        or string.find(lower, "pin", 1, true) ~= nil
        or string.find(lower, "cell", 1, true) ~= nil
end

local function getItemDisplayOrLabelText(obj)
    local names = { obj.Name }
    if obj.Parent and obj.Parent ~= DroppedItemsFolder then
        table.insert(names, obj.Parent.Name)
    end
    for _, attrName in ipairs({ "DisplayName", "ItemName", "Title", "Label" }) do
        local attrVal = obj:GetAttribute(attrName)
        if typeof(attrVal) == "string" and attrVal ~= "" then
            table.insert(names, attrVal)
        end
    end
    for _, desc in ipairs(obj:GetDescendants()) do
        if desc:IsA("TextLabel") and desc.Text ~= "" then
            table.insert(names, desc.Text)
        elseif desc:IsA("StringValue") and desc.Value ~= "" then
            table.insert(names, desc.Value)
        end
    end
    return names
end

local function shouldPickupObject(obj)
    local candidateNames = getItemDisplayOrLabelText(obj)
    for _, n in ipairs(candidateNames) do
        if isInList(n, cfg.Blacklist) then
            return false
        end
    end

    if cfg.LastLoot then
        local lootList = cfg.LastLootItems or {}
        for _, n in ipairs(candidateNames) do
            if isInList(n, lootList) or isBatteryLikeItem(n) then
                return true
            end
        end
        return false
    end

    if cfg.AllItems then
        return true
    end

    for _, n in ipairs(candidateNames) do
        if isInList(n, cfg.Whitelist) then
            return true
        end
    end
    return false
end

local function getItemPart(obj)
    if obj:IsA("BasePart") then return obj end
    if obj:IsA("Model") or obj:IsA("Tool") then
        return obj.PrimaryPart or obj:FindFirstChild("Handle") or obj:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function isValidMob(obj)
    if not obj or not obj:IsA("Model") or obj == LocalPlayer.Character then return false end
    if Players:GetPlayerFromCharacter(obj) ~= nil then return false end
    local hum = obj:FindFirstChildOfClass("Humanoid")
    local root = obj:FindFirstChild("HumanoidRootPart") or obj:FindFirstChild("Torso") or obj.PrimaryPart
    if not hum or hum.Health <= 0 or not root then return false end
    return true, hum, root
end

-- // HỖ TRỢ MOVEMENT //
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
    local _, _, hum = getCharacter()
    if hum and hum.Parent then
        pcall(function() hum.WalkSpeed = 16 end)
    end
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
-- GIAO DIỆN UI (6 TAB: AURA | PICKUP | MOB ESP | ITEM ESP | PLAYER | MISC)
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
ScreenGui.Name = "SAR_Hub_UI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = guiParent

local MainFrame = Instance.new("Frame")
MainFrame.Name = "Main"
MainFrame.Size = UDim2.new(0, 415, 0, 445)
MainFrame.Position = UDim2.new(0, 30, 0.5, -222)
MainFrame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 8)

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = Color3.fromRGB(55, 55, 68)
MainStroke.Thickness = 1
MainStroke.Parent = MainFrame

local TopBar = Instance.new("Frame")
TopBar.Size = UDim2.new(1, 0, 0, 36)
TopBar.BackgroundColor3 = Color3.fromRGB(24, 24, 30)
TopBar.BorderSizePixel = 0
TopBar.Parent = MainFrame
Instance.new("UICorner", TopBar).CornerRadius = UDim.new(0, 8)

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, -80, 1, 0)
Title.Position = UDim2.new(0, 12, 0, 0)
Title.BackgroundTransparency = 1
Title.Text = "SAR HUB v15 | Auto-Save Config"
Title.TextColor3 = Color3.fromRGB(235, 235, 245)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 14
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Parent = TopBar

local MinBtn = Instance.new("TextButton")
MinBtn.Size = UDim2.new(0, 26, 0, 26)
MinBtn.Position = UDim2.new(1, -60, 0, 5)
MinBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
MinBtn.Text = "-"
MinBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 16
MinBtn.Parent = TopBar
Instance.new("UICorner", MinBtn).CornerRadius = UDim.new(0, 6)

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 26, 0, 26)
CloseBtn.Position = UDim2.new(1, -30, 0, 5)
CloseBtn.BackgroundColor3 = Color3.fromRGB(160, 45, 55)
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 13
CloseBtn.Parent = TopBar
Instance.new("UICorner", CloseBtn).CornerRadius = UDim.new(0, 6)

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

-- 6 Tabs
local TabBar = Instance.new("Frame")
TabBar.Size = UDim2.new(1, -20, 0, 30)
TabBar.Position = UDim2.new(0, 10, 0, 44)
TabBar.BackgroundTransparency = 1
TabBar.Parent = MainFrame

local TabLayout = Instance.new("UIListLayout")
TabLayout.FillDirection = Enum.FillDirection.Horizontal
TabLayout.Padding = UDim.new(0, 4)
TabLayout.Parent = TabBar

local function makeTabBtn(text)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1 / 6, -3.4, 1, 0)
    btn.BackgroundColor3 = Color3.fromRGB(32, 32, 42)
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(200, 200, 215)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 11
    btn.Parent = TabBar
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    return btn
end

local CombatTabBtn = makeTabBtn("Aura")
local PickupTabBtn = makeTabBtn("Pickup")
local ESPTabBtn = makeTabBtn("Mob ESP")
local ItemTabBtn = makeTabBtn("Item ESP")
local PlayerTabBtn = makeTabBtn("Player")
local MiscTabBtn = makeTabBtn("Misc")

local function makePage()
    local page = Instance.new("ScrollingFrame")
    page.Size = UDim2.new(1, -20, 1, -88)
    page.Position = UDim2.new(0, 10, 0, 80)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 4
    page.ScrollBarImageColor3 = Color3.fromRGB(115, 85, 255)
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Parent = MainFrame

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 6)
    layout.Parent = page
    return page
end

local CombatPage = makePage()
local PickupPage = makePage()
local ESPPage = makePage()
local ItemPage = makePage()
local PlayerPage = makePage()
local MiscPage = makePage()

PickupPage.Visible = false
ESPPage.Visible = false
ItemPage.Visible = false
PlayerPage.Visible = false
MiscPage.Visible = false

local tabMap = {
    Combat = { Page = CombatPage, Btn = CombatTabBtn },
    Pickup = { Page = PickupPage, Btn = PickupTabBtn },
    ESP    = { Page = ESPPage,    Btn = ESPTabBtn },
    Item   = { Page = ItemPage,   Btn = ItemTabBtn },
    Player = { Page = PlayerPage, Btn = PlayerTabBtn },
    Misc   = { Page = MiscPage,   Btn = MiscTabBtn },
}

local activeTab = "Combat"
local function setActiveTab(name)
    activeTab = name
    for k, item in pairs(tabMap) do
        local isSel = (k == name)
        item.Page.Visible = isSel
        item.Btn.BackgroundColor3 = isSel and Color3.fromRGB(115, 85, 255) or Color3.fromRGB(32, 32, 42)
        item.Btn.TextColor3 = isSel and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(190, 190, 205)
    end
end

setActiveTab("Combat")
CombatTabBtn.MouseButton1Click:Connect(function() setActiveTab("Combat") end)
PickupTabBtn.MouseButton1Click:Connect(function() setActiveTab("Pickup") end)
ESPTabBtn.MouseButton1Click:Connect(function() setActiveTab("ESP") end)
ItemTabBtn.MouseButton1Click:Connect(function() setActiveTab("Item") end)
PlayerTabBtn.MouseButton1Click:Connect(function() setActiveTab("Player") end)
MiscTabBtn.MouseButton1Click:Connect(function() setActiveTab("Misc") end)

local minimized = false
MinBtn.MouseButton1Click:Connect(function()
    minimized = not minimized
    TabBar.Visible = not minimized
    for k, item in pairs(tabMap) do
        item.Page.Visible = (not minimized) and (k == activeTab)
    end
    MainFrame.Size = minimized and UDim2.new(0, 415, 0, 36) or UDim2.new(0, 415, 0, 445)
    MinBtn.Text = minimized and "+" or "-"
end)

local UIRefreshers = {}

local function refreshAllUI()
    for _, fn in ipairs(UIRefreshers) do
        pcall(fn)
    end
end

local function addToggle(parent, label, getState, setState, colorBadge)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -6, 0, 32)
    row.BackgroundColor3 = Color3.fromRGB(26, 26, 34)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

    local offsetX = 10
    if colorBadge then
        local swatch = Instance.new("Frame")
        swatch.Size = UDim2.new(0, 14, 0, 14)
        swatch.Position = UDim2.new(0, 10, 0.5, -7)
        swatch.BackgroundColor3 = colorBadge
        swatch.BorderSizePixel = 0
        swatch.Parent = row
        Instance.new("UICorner", swatch).CornerRadius = UDim.new(0, 3)
        offsetX = 30
    end

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -(offsetX + 60), 1, 0)
    txt.Position = UDim2.new(0, offsetX, 0, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = Color3.fromRGB(225, 225, 235)
    txt.Font = Enum.Font.Gotham
    txt.TextSize = 12
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 44, 0, 20)
    btn.Position = UDim2.new(1, -52, 0.5, -10)
    btn.Text = ""
    btn.Parent = row
    Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.Parent = btn
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

    local function refresh()
        local state = getState()
        btn.BackgroundColor3 = state and Color3.fromRGB(115, 85, 255) or Color3.fromRGB(60, 60, 72)
        knob.Position = state and UDim2.new(1, -17, 0.5, -7) or UDim2.new(0, 3, 0.5, -7)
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
    row.Size = UDim2.new(1, -6, 0, 32)
    row.BackgroundColor3 = Color3.fromRGB(26, 26, 34)
    row.Parent = parent
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

    local txt = Instance.new("TextLabel")
    txt.Size = UDim2.new(1, -135, 1, 0)
    txt.Position = UDim2.new(0, 10, 0, 0)
    txt.BackgroundTransparency = 1
    txt.Text = label
    txt.TextColor3 = Color3.fromRGB(225, 225, 235)
    txt.Font = Enum.Font.Gotham
    txt.TextSize = 12
    txt.TextXAlignment = Enum.TextXAlignment.Left
    txt.Parent = row

    local minus = Instance.new("TextButton")
    minus.Size = UDim2.new(0, 24, 0, 22)
    minus.Position = UDim2.new(1, -124, 0.5, -11)
    minus.BackgroundColor3 = Color3.fromRGB(45, 45, 58)
    minus.Text = "-"
    minus.TextColor3 = Color3.fromRGB(240, 240, 245)
    minus.Font = Enum.Font.GothamBold
    minus.TextSize = 14
    minus.Parent = row
    Instance.new("UICorner", minus).CornerRadius = UDim.new(0, 5)

    local valLabel = Instance.new("TextLabel")
    valLabel.Size = UDim2.new(0, 66, 0, 22)
    valLabel.Position = UDim2.new(1, -98, 0.5, -11)
    valLabel.BackgroundTransparency = 1
    valLabel.TextColor3 = Color3.fromRGB(165, 145, 255)
    valLabel.Font = Enum.Font.GothamBold
    valLabel.TextSize = 11
    valLabel.Parent = row

    local plus = Instance.new("TextButton")
    plus.Size = UDim2.new(0, 24, 0, 22)
    plus.Position = UDim2.new(1, -30, 0.5, -11)
    plus.BackgroundColor3 = Color3.fromRGB(45, 45, 58)
    plus.Text = "+"
    plus.TextColor3 = Color3.fromRGB(240, 240, 245)
    plus.Font = Enum.Font.GothamBold
    plus.TextSize = 14
    plus.Parent = row
    Instance.new("UICorner", plus).CornerRadius = UDim.new(0, 5)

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
    btn.Size = UDim2.new(1, -6, 0, 32)
    btn.BackgroundColor3 = Color3.fromRGB(48, 42, 78)
    btn.Text = text
    btn.TextColor3 = Color3.fromRGB(240, 240, 255)
    btn.Font = Enum.Font.GothamSemibold
    btn.TextSize = 12
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
    btn.MouseButton1Click:Connect(function() callback(btn) end)
    return btn
end

-- Controls Kill Aura
bindConfigToggle(CombatPage, "Bật Kill Aura (AoE Remote)", "KillAura")
bindConfigToggle(CombatPage, "Tự cầm vũ khí (Auto-Equip)", "AutoEquip")
bindConfigToggle(CombatPage, "Hiện vòng tròn + Snapline", "ShowTargetIndicator")
bindConfigToggle(CombatPage, "Extended Range (+2 studs)", "ExtendedRange")
addStepper(CombatPage, "Tầm đánh (Base Range)", "BaseRange", 4, 30, 2, " st")
addStepper(CombatPage, "Tốc độ đánh (Delay)", "SwingDelay", 0.05, 1.0, 0.05, "s")
addStepper(CombatPage, "Max Targets / Swing", "MaxHitTargets", 4, 100, 4, " mob")
addStepper(CombatPage, "Batch Size", "BatchSize", 2, 50, 2, " mob")
local priorityBtn = addButton(CombatPage, "Ưu tiên: " .. cfg.TargetPriority, function(btn)
    cfg.TargetPriority = (cfg.TargetPriority == "Nearest") and "LowestHP" or "Nearest"
    btn.Text = "Ưu tiên: " .. cfg.TargetPriority
    requestAutoSave()
end)
table.insert(UIRefreshers, function()
    priorityBtn.Text = "Ưu tiên: " .. cfg.TargetPriority
end)

-- Controls Auto Pickup (Đã gộp Pin & Gói pin trực tiếp vào All Items và Last Loot)
bindConfigToggle(PickupPage, "Bật Auto Pickup", "AutoPickup")
bindConfigToggle(PickupPage, "Nhặt tất cả (All Items + Pin/Pack)", "AllItems")
bindConfigToggle(PickupPage, "Last Loot (Chỉ đồ cuối game)", "LastLoot")

do
    local lootInfoRow = Instance.new("Frame")
    lootInfoRow.Size = UDim2.new(1, -6, 0, 46)
    lootInfoRow.BackgroundColor3 = Color3.fromRGB(22, 22, 30)
    lootInfoRow.Parent = PickupPage
    Instance.new("UICorner", lootInfoRow).CornerRadius = UDim.new(0, 6)

    local lootInfoTxt = Instance.new("TextLabel")
    lootInfoTxt.Size = UDim2.new(1, -16, 1, 0)
    lootInfoTxt.Position = UDim2.new(0, 8, 0, 0)
    lootInfoTxt.BackgroundTransparency = 1
    lootInfoTxt.Text = "Last Loot: Medkit, Bandage, Compound R/S/I, Grenade, Molotov, Flashbang, Tear Gas, Battery & Battery Pack (Gói pin)"
    lootInfoTxt.TextColor3 = Color3.fromRGB(175, 175, 195)
    lootInfoTxt.Font = Enum.Font.Gotham
    lootInfoTxt.TextSize = 11
    lootInfoTxt.TextWrapped = true
    lootInfoTxt.TextXAlignment = Enum.TextXAlignment.Left
    lootInfoTxt.Parent = lootInfoRow
end
addStepper(PickupPage, "Phạm vi nhặt", "PickupRadius", 5, 100, 5, " st")
addStepper(PickupPage, "Độ trễ nhặt", "PickupDelay", 0.05, 1.0, 0.05, "s")
bindConfigToggle(PickupPage, "A1 - Remote (PickUpItem)", "UsePickUpRemote")
bindConfigToggle(PickupPage, "A2 - Remote (AdjustBackpack)", "UseBackpackRemote")
bindConfigToggle(PickupPage, "B - Touch Simulate", "UseTouch")
bindConfigToggle(PickupPage, "C - ProximityPrompt", "UsePrompt")

-- Controls Mob ESP
bindConfigToggle(ESPPage, "Bật Mob ESP", "MobESP", function(state)
    if not state then clearAllMobESP() end
end)
bindConfigToggle(ESPPage, "Chams (Tô xuyên tường)", "ESPChams")
bindConfigToggle(ESPPage, "Khung bao quanh (Box)", "ESPBoxes")
bindConfigToggle(ESPPage, "Tên quái (Show Names)", "ESPNames")
bindConfigToggle(ESPPage, "Máu quái (Show HP)", "ESPHealth")
bindConfigToggle(ESPPage, "Khoảng cách (Show Distance)", "ESPDistance")
addStepper(ESPPage, "Cỡ chữ (Text Size)", "TextSize", 10, 24, 1, "px")
addStepper(ESPPage, "Fill Transparency", "FillTransparency", 0, 1, 0.1, "")
addStepper(ESPPage, "Outline Transparency", "OutlineTransparency", 0, 1, 0.1, "")
addStepper(ESPPage, "Max Distance", "ESPMaxDistance", 50, 1500, 50, " st")

-- Controls Item ESP
bindConfigToggle(ItemPage, "Bật Item ESP", "ItemESP", function(state)
    if not state then clearAllItemESP() end
end)
bindConfigToggle(ItemPage, "Item Chams (Tô màu xuyên tường)", "ItemChams")
bindConfigToggle(ItemPage, "Hiện khoảng cách Item", "ItemShowDistance")
addButton(ItemPage, "Liệt kê Fuel Items (Console/File)", function(btn)
    local list = listAllFuelItems()
    btn.Text = "Fuel Items: " .. tostring(#list) .. " (Đã lưu txt)"
    task.delay(3, function()
        if btn and btn.Parent then
            btn.Text = "Liệt kê Fuel Items (Console/File)"
        end
    end)
end)
addStepper(ItemPage, "Item Fill Transparency", "ItemFillTransparency", 0, 1, 0.1, "")
addStepper(ItemPage, "Item Outline Transparency", "ItemOutlineTransparency", 0, 1, 0.1, "")
addStepper(ItemPage, "Item Max Distance", "ItemMaxDistance", 50, 2000, 50, " st")

local orderedCategories = {
    { key = "Gun", label = "Gun ESP" },
    { key = "Melee", label = "Melee ESP" },
    { key = "Medical", label = "Medical ESP" },
    { key = "Armor", label = "Armor ESP" },
    { key = "Food", label = "Food ESP" },
    { key = "Resources", label = "Resources ESP" },
    { key = "Fuel", label = "Fuel ESP" },
    { key = "Abilities", label = "Abilities ESP" },
    { key = "Other", label = "Other Items ESP" },
}

for _, catInfo in ipairs(orderedCategories) do
    local cKey = catInfo.key
    addToggle(
        ItemPage,
        catInfo.label,
        function() return cfg.ItemCategories[cKey] end,
        function(v) cfg.ItemCategories[cKey] = v end,
        ITEM_CATEGORY_META[cKey].Color
    )
end

-- Controls Player Movement
bindConfigToggle(PlayerPage, "Speed Hack", "SpeedHack", function(state)
    if not state then
        local _, _, hum = getCharacter()
        if hum then pcall(function() hum.WalkSpeed = 16 end) end
    end
end)
addStepper(PlayerPage, "Walk Speed", "WalkSpeed", 16, 200, 5, " st/s")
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

-- Controls Misc
local listeningBind = false
local bindBtn
bindBtn = addButton(MiscPage, "Menu Keybind: " .. getToggleKeyLabel() .. " (Click đổi)", function(btn)
    if listeningBind then
        currentBindIndex = (currentBindIndex % #BINDABLE_KEYS) + 1
        cfg.MenuToggleKey = BINDABLE_KEYS[currentBindIndex].key
        listeningBind = false
        btn.Text = "Menu Keybind: " .. getToggleKeyLabel() .. " (Click đổi)"
        requestAutoSave()
    else
        listeningBind = true
        btn.Text = "Nhấn phím bất kỳ để bind..."
    end
end)
table.insert(UIRefreshers, function()
    if not listeningBind then
        bindBtn.Text = "Menu Keybind: " .. getToggleKeyLabel() .. " (Click đổi)"
    end
end)

bindConfigToggle(MiscPage, "Anti-AFK", "AntiAFK")
bindConfigToggle(MiscPage, "Fullbright", "Fullbright", function(state)
    applyFullbright(state)
end)
bindConfigToggle(MiscPage, "Remove Fog", "RemoveFog", function(state)
    applyRemoveFog(state)
end)

bindConfigToggle(MiscPage, "Auto Save Settings (workspace)", "AutoSave", function(state)
    if state then
        saveConfigNow()
    end
end)

addButton(MiscPage, "Save Settings Now", function(btn)
    local _, msg = saveConfigNow()
    btn.Text = msg
    task.delay(2.5, function()
        if btn and btn.Parent then
            btn.Text = "Save Settings Now"
        end
    end)
end)

addButton(MiscPage, "Reset Default Settings", function(btn)
    for k, v in pairs(DEFAULT_CONFIG) do
        cfg[k] = (type(v) == "table") and deepCopy(v) or v
    end
    resetMovementDefaults()
    applyFullbright(cfg.Fullbright)
    applyRemoveFog(cfg.RemoveFog)
    refreshAllUI()
    saveConfigNow()
    btn.Text = "Đã khôi phục mặc định & lưu!"
    task.delay(2.5, function()
        if btn and btn.Parent then
            btn.Text = "Reset Default Settings"
        end
    end)
end)

-- Lắng nghe phím tắt đóng/mở menu
table.insert(Connections, UserInputService.InputBegan:Connect(function(input, gp)
    if not Running then return end
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if listeningBind then
            if input.KeyCode ~= Enum.KeyCode.Unknown then
                cfg.MenuToggleKey = input.KeyCode
                listeningBind = false
                if bindBtn and bindBtn.Parent then
                    bindBtn.Text = "Menu Keybind: " .. input.KeyCode.Name .. " (Click đổi)"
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
-- LOGIC 1: AUTO PICKUP (HỖ TRỢ ĐẦY ĐỦ PIN & BATTERY PACK TRONG CẢ ALL & LAST LOOT)
-- ============================================================================
local function tryPickupItem(item, part, hrp)
    -- Thử cả item và Model/Tool cha (trường hợp Battery Pack gồm nhiều part/model con)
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
end

task.spawn(function()
    while Running do
        if cfg.AutoPickup then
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
                    if item.Parent and shouldPickupObject(item) then
                        local part = getItemPart(item)
                        if part and part.Parent and (hrp.Position - part.Position).Magnitude <= cfg.PickupRadius then
                            tryPickupItem(item, part, hrp)
                        end
                    end
                end
            end
        end
        task.wait(cfg.PickupDelay)
    end
end)

-- ============================================================================
-- LOGIC 2: KILL AURA CHUẨN REMOTE (tool.Swing + tool.HitTargets)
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
        local ok, hum, root = isValidMob(obj)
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

local CurrentPrimaryTarget = nil

task.spawn(function()
    while Running do
        if cfg.KillAura then
            local char, hrp, hum = getCharacter()
            if char and hrp and hum and hum.Health > 0 then
                local effectiveRange = cfg.BaseRange + (cfg.ExtendedRange and 2 or 0)
                local mobs = getMobsInRange(hrp, effectiveRange)

                if #mobs > 0 then
                    CurrentPrimaryTarget = mobs[1].Root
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
                                        local okMob, mHum = isValidMob(candidate)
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
                    CurrentPrimaryTarget = nil
                    task.wait(0.05)
                end
            else
                CurrentPrimaryTarget = nil
                task.wait(0.3)
            end
        else
            CurrentPrimaryTarget = nil
            task.wait(0.2)
        end
    end
end)

-- ============================================================================
-- LOGIC 3, 4 & 5: MOB ESP + ITEM ESP + PLAYER MOVEMENT (RENDERSTEPPED)
-- ============================================================================
local GOLD_COLOR = Color3.fromRGB(255, 195, 50)
local CHAMS_FILL = Color3.fromRGB(255, 55, 55)

local function getFlyDirection(hum)
    local moveDir = hum and hum.MoveDirection or Vector3.zero
    if moveDir.Magnitude > 0.05 then
        local camLook = Camera.CFrame.LookVector
        local camRight = Camera.CFrame.RightVector
        local forward = Vector3.new(camLook.X, 0, camLook.Z)
        local right = Vector3.new(camRight.X, 0, camRight.Z)
        local dir = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + forward end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - forward end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + right end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - right end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.yAxis end
        if dir.Magnitude > 0.01 then
            return dir.Unit
        end
        return moveDir.Unit
    end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then return Vector3.yAxis end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then return -Vector3.yAxis end
    return Vector3.zero
end

table.insert(Connections, RunService.RenderStepped:Connect(function()
    if not Running then return end

    local char, myHRP, hum = getCharacter()

    -- // 5. PLAYER MOVEMENT //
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
            local dir = getFlyDirection(hum)
            flyBodyVel.Velocity = dir * cfg.FlySpeed
            local look = Camera.CFrame.LookVector
            flyBodyGyro.CFrame = CFrame.lookAt(myHRP.Position, myHRP.Position + Vector3.new(look.X, look.Y * 0.4, look.Z))
        elseif flyBodyVel or flyBodyGyro then
            stopFly()
        end
    end

    -- // TARGET INDICATOR //
    if hasDrawing then
        if not cfg.KillAura or not cfg.ShowTargetIndicator or not CurrentPrimaryTarget or not CurrentPrimaryTarget.Parent then
            if Snapline then Snapline.Visible = false end
            if TargetCircle then TargetCircle.Visible = false end
        else
            local screenPos, onScreen = Camera:WorldToViewportPoint(CurrentPrimaryTarget.Position)
            if onScreen then
                local vp = Camera.ViewportSize
                Snapline.From = Vector2.new(vp.X / 2, vp.Y)
                Snapline.To = Vector2.new(screenPos.X, screenPos.Y)
                Snapline.Visible = true

                TargetCircle.Position = Vector2.new(screenPos.X, screenPos.Y)
                TargetCircle.Visible = true
            else
                Snapline.Visible = false
                TargetCircle.Visible = false
            end
        end
    end

    -- // 3. MOB ESP //
    if not cfg.MobESP then
        for _, entry in pairs(ESPObjects) do
            if entry.Highlight then entry.Highlight.Enabled = false end
            if entry.Box then entry.Box.Visible = false end
            if entry.Info then entry.Info.Visible = false end
        end
    else
        CharactersFolder = CharactersFolder or workspace:FindFirstChild("Characters")
        local container = CharactersFolder or workspace
        local activeMobs = {}

        for _, obj in ipairs(container:GetChildren()) do
            local ok, mHum, root = isValidMob(obj)
            if ok then
                activeMobs[obj] = true
                local dist = myHRP and (myHRP.Position - root.Position).Magnitude or 0

                local entry = ESPObjects[obj]
                if not entry then
                    entry = createESPVisuals(obj)
                    ESPObjects[obj] = entry
                end

                if dist <= cfg.ESPMaxDistance then
                    if entry.Highlight then
                        if cfg.ESPChams then
                            entry.Highlight.Adornee = obj
                            entry.Highlight.FillColor = CHAMS_FILL
                            entry.Highlight.OutlineColor = GOLD_COLOR
                            entry.Highlight.FillTransparency = math.clamp(cfg.FillTransparency, 0, 1)
                            entry.Highlight.OutlineTransparency = math.clamp(cfg.OutlineTransparency, 0, 1)
                            entry.Highlight.Enabled = true
                        else
                            entry.Highlight.Enabled = false
                        end
                    end

                    if hasDrawing then
                        local head = obj:FindFirstChild("Head")
                        local topWorld = head and (head.Position + Vector3.new(0, 0.9, 0)) or (root.Position + Vector3.new(0, 2.5, 0))
                        local bottomWorld = root.Position - Vector3.new(0, 3.0, 0)

                        local topScreen, topVis = Camera:WorldToViewportPoint(topWorld)
                        local bottomScreen, botVis = Camera:WorldToViewportPoint(bottomWorld)

                        if (topVis or botVis) and topScreen.Z > 0 then
                            local boxHeight = math.max(14, math.abs(bottomScreen.Y - topScreen.Y))
                            local boxWidth = math.max(12, boxHeight * 0.56)
                            local centerX = topScreen.X

                            if entry.Box then
                                if cfg.ESPBoxes then
                                    entry.Box.Size = Vector2.new(boxWidth, boxHeight)
                                    entry.Box.Position = Vector2.new(centerX - boxWidth / 2, topScreen.Y)
                                    entry.Box.Color = GOLD_COLOR
                                    entry.Box.Visible = true
                                else
                                    entry.Box.Visible = false
                                end
                            end

                            if entry.Info then
                                local lines = {}
                                if cfg.ESPNames then
                                    table.insert(lines, obj.Name)
                                end
                                if cfg.ESPHealth then
                                    table.insert(lines, string.format("HP: %d/%d", math.ceil(mHum.Health), math.ceil(mHum.MaxHealth)))
                                end
                                if cfg.ESPDistance and myHRP then
                                    table.insert(lines, string.format("[%dm]", math.floor(dist)))
                                end

                                if #lines > 0 then
                                    local tSize = math.clamp(cfg.TextSize, 8, 30)
                                    entry.Info.Size = tSize
                                    entry.Info.Text = table.concat(lines, "\n")
                                    entry.Info.Color = GOLD_COLOR
                                    entry.Info.Position = Vector2.new(centerX, topScreen.Y - (#lines * (tSize + 2)) - 4)
                                    entry.Info.Visible = true
                                else
                                    entry.Info.Visible = false
                                end
                            end
                        else
                            if entry.Box then entry.Box.Visible = false end
                            if entry.Info then entry.Info.Visible = false end
                        end
                    end
                else
                    if entry.Highlight then entry.Highlight.Enabled = false end
                    if entry.Box then entry.Box.Visible = false end
                    if entry.Info then entry.Info.Visible = false end
                end
            end
        end

        for model in pairs(ESPObjects) do
            if not activeMobs[model] then
                removeESPForModel(model)
            end
        end
    end

    -- // 4. ITEM ESP //
    if not cfg.ItemESP then
        for _, entry in pairs(ItemESPObjects) do
            if entry.Highlight then entry.Highlight.Enabled = false end
            if entry.Label then entry.Label.Visible = false end
        end
    else
        DroppedItemsFolder = DroppedItemsFolder or workspace:FindFirstChild("DroppedItems")
        local activeItems = {}

        if DroppedItemsFolder then
            for _, item in ipairs(DroppedItemsFolder:GetChildren()) do
                local part = getItemPart(item)
                if part and part.Parent then
                    activeItems[item] = true
                    local cat, catColor = classifyItem(item)
                    local catEnabled = cfg.ItemCategories[cat]
                    local dist = myHRP and (myHRP.Position - part.Position).Magnitude or 0

                    local entry = ItemESPObjects[item]
                    if not entry then
                        entry = createItemESPVisuals(item)
                        ItemESPObjects[item] = entry
                    end

                    if catEnabled and dist <= cfg.ItemMaxDistance then
                        if entry.Highlight then
                            if cfg.ItemChams then
                                entry.Highlight.Adornee = item
                                entry.Highlight.FillColor = catColor
                                entry.Highlight.OutlineColor = catColor
                                entry.Highlight.FillTransparency = math.clamp(cfg.ItemFillTransparency, 0, 1)
                                entry.Highlight.OutlineTransparency = math.clamp(cfg.ItemOutlineTransparency, 0, 1)
                                entry.Highlight.Enabled = true
                            else
                                entry.Highlight.Enabled = false
                            end
                        end

                        if hasDrawing and entry.Label then
                            local posScreen, onScreen = Camera:WorldToViewportPoint(part.Position + Vector3.new(0, 0.8, 0))
                            if onScreen and posScreen.Z > 0 then
                                local txt = item.Name
                                if cfg.ItemShowDistance and myHRP then
                                    txt = string.format("%s [%dm]", item.Name, math.floor(dist))
                                end
                                entry.Label.Size = math.clamp(cfg.TextSize - 1, 9, 24)
                                entry.Label.Text = txt
                                entry.Label.Color = catColor
                                entry.Label.Position = Vector2.new(posScreen.X, posScreen.Y)
                                entry.Label.Visible = true
                            else
                                entry.Label.Visible = false
                            end
                        end
                    else
                        if entry.Highlight then entry.Highlight.Enabled = false end
                        if entry.Label then entry.Label.Visible = false end
                    end
                end
            end
        end

        for item in pairs(ItemESPObjects) do
            if not activeItems[item] then
                removeItemESP(item)
            end
        end
    end
end))

-- // DỌN DẸP KHI ĐÓNG UI //
local function cleanup()
    Running = false
    if cfg.AutoSave then
        pcall(saveConfigNow)
    end
    pcall(function()
        resetMovementDefaults()
        applyFullbright(false)
        applyRemoveFog(false)
    end)
    for _, conn in ipairs(Connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(Connections)
    clearAllMobESP()
    clearAllItemESP()
    if Snapline then pcall(function() Snapline:Remove() end) end
    if TargetCircle then pcall(function() TargetCircle:Remove() end) end
    if ScreenGui then pcall(function() ScreenGui:Destroy() end) end
end

getgenv().SAR_Hub_Cleanup = cleanup
CloseBtn.MouseButton1Click:Connect(cleanup)

-- Tạo file mặc định ngay nếu chưa từng có file save
if not loadedSavedConfig and cfg.AutoSave then
    pcall(saveConfigNow)
end

print("[SAR Hub v15] Loaded! " .. (loadedSavedConfig and "Đã tự động tải cấu hình từ workspace/" .. CONFIG_FILE or "Đã tạo file cấu hình mặc định workspace/" .. CONFIG_FILE))
