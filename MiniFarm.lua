--==================================================
-- MINI PRUEBA: FARM REGALOS (solo esta opcion)
-- Archivo unico: ejecutalo directo, no hace falta writefile/appendfile.
--==================================================

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local repo = "https://raw.githubusercontent.com/deividcomsono/Obsidian/refs/heads/main/"

local success, Library = pcall(function()
    return loadstring(game:HttpGet(repo .. "Library.lua"))()
end)

if not success or not Library then
    warn("MINI: No se pudo cargar Obsidian.")
    return
end

local function notify(text)
    Library:Notify({
        Title = "MINI PRUEBA",
        Description = text,
        Time = 3,
    })
end

local Settings = {
    FarmEnabled = false,
    FarmSettle = 0.1,    -- espera tras teletransportarte
    FarmWait = 0.25,     -- espera tras interactuar
    FarmTries = 2,       -- intentos por regalo
    FarmRescan = 3,      -- segundos de espera si no hay regalos
    FarmHeight = 2,      -- studs por encima del regalo
}

local GiftKeywords = {"gift", "present", "regalo"}

-- si el objeto se llama asi NO es un regalo
local GiftIgnore = {"wall", "pared", "spawn", "location", "marker", "point"}

local farmToken = 0

--==================================================
-- UTILIDADES
--==================================================

local function getMyRoot()
    local character = LocalPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function nameMatches(text, keywords)
    text = string.lower(text)

    for _, keyword in ipairs(keywords) do
        if string.find(text, keyword, 1, true) then
            return true
        end
    end

    return false
end

local function isInsideCharacter(object)
    local model = object:FindFirstAncestorWhichIsA("Model")

    while model do
        if model:FindFirstChildOfClass("Humanoid") then
            return true
        end

        model = model:FindFirstAncestorWhichIsA("Model")
    end

    return false
end

local function getRootPart(object)
    if object:IsA("BasePart") then
        return object
    end

    if object:IsA("Model") then
        return object.PrimaryPart
            or object:FindFirstChildWhichIsA("BasePart", true)
    end

    return object:FindFirstChildWhichIsA("BasePart", true)
end

-- texto del prompt + nombre de sus padres cercanos
local function promptText(prompt)
    local text = prompt.ActionText .. " " .. prompt.ObjectText
        .. " " .. prompt.Name

    local parent = prompt.Parent

    for _ = 1, 4 do
        if not parent or parent == Workspace then
            break
        end

        text = text .. " " .. parent.Name
        parent = parent.Parent
    end

    return text
end

local function hasGiftAncestor(object, stopAt)
    local parent = object.Parent

    while parent and parent ~= stopAt do
        if nameMatches(parent.Name, GiftKeywords) then
            return true
        end

        parent = parent.Parent
    end

    return false
end

-- un regalo real se puede recoger: prompt activo o ClickDetector
local function hasInteraction(object)
    for _, d in ipairs(object:GetDescendants()) do
        if (d:IsA("ProximityPrompt") and d.Enabled)
            or d:IsA("ClickDetector") then
            return true
        end
    end

    return false
end

--==================================================
-- BUSCAR REGALOS (solo partida: Workspace.Map.Ingame)
--==================================================

local function findGifts()
    local items = {}
    local map = Workspace:FindFirstChild("Map")
    local ingame = map and map:FindFirstChild("Ingame")

    -- sin carpeta Ingame = lobby, no hay regalos de partida
    if not ingame then
        return items
    end

    local function add(object, root, prompt)
        if not root then
            return
        end

        if nameMatches(object.Name, GiftIgnore)
            or nameMatches(root.Name, GiftIgnore)
            or (object.Parent and nameMatches(object.Parent.Name, GiftIgnore)) then
            return
        end

        for _, other in ipairs(items) do
            if (other.Root.Position - root.Position).Magnitude < 2 then
                return
            end
        end

        items[#items + 1] = {Object = object, Root = root, Prompt = prompt}
    end

    local count = 0

    for _, object in ipairs(ingame:GetDescendants()) do
        count += 1

        if count % 250 == 0 then
            task.wait()
        end

        if object.Parent then
            if object:IsA("ProximityPrompt") then
                if object.Enabled
                    and nameMatches(promptText(object), GiftKeywords)
                    and not isInsideCharacter(object) then
                    local part = object.Parent

                    if part and part:IsA("Attachment") then
                        part = part.Parent
                    end

                    local root = nil

                    if part and part:IsA("BasePart") then
                        root = part
                    else
                        local model = object:FindFirstAncestorWhichIsA("Model")
                        root = model and getRootPart(model)
                    end

                    add(object, root, object)
                end
            elseif (object:IsA("Model") or object:IsA("BasePart"))
                and nameMatches(object.Name, GiftKeywords)
                and not hasGiftAncestor(object, ingame)
                and not isInsideCharacter(object)
                and hasInteraction(object) then
                add(
                    object,
                    getRootPart(object),
                    object:FindFirstChildWhichIsA("ProximityPrompt", true)
                )
            end
        end
    end

    return items
end

--==================================================
-- FARM REGALOS
--==================================================

local function interactGift(item, root)
    local prompt = item.Prompt

    if prompt then
        pcall(function()
            prompt.HoldDuration = 0
            prompt.RequiresLineOfSight = false
            prompt.MaxActivationDistance = math.max(prompt.MaxActivationDistance, 20)
        end)

        if fireproximityprompt then
            pcall(fireproximityprompt, prompt)
        else
            pcall(function()
                prompt:InputHoldBegin()
                task.wait()
                prompt:InputHoldEnd()
            end)
        end
    end

    local click = item.Object:FindFirstChildWhichIsA("ClickDetector", true)

    if click and fireclickdetector then
        pcall(fireclickdetector, click)
    end

    if firetouchinterest then
        pcall(function()
            firetouchinterest(root, item.Root, 0)
            firetouchinterest(root, item.Root, 1)
        end)
    end
end

local function giftGone(item)
    if not item.Object.Parent or not item.Root.Parent then
        return true
    end

    local prompt = item.Prompt

    if prompt and (not prompt.Parent or not prompt.Enabled) then
        return true
    end

    return false
end

local function collectGift(item, token)
    for _ = 1, Settings.FarmTries do
        if not (Settings.FarmEnabled and farmToken == token) then
            return false
        end

        if giftGone(item) then
            return true
        end

        local root = getMyRoot()

        if not root then
            return false
        end

        root.AssemblyLinearVelocity = Vector3.zero
        root.CFrame = item.Root.CFrame * CFrame.new(0, Settings.FarmHeight, 0)

        task.wait(Settings.FarmSettle)
        interactGift(item, root)
        task.wait(Settings.FarmWait)

        if giftGone(item) then
            return true
        end
    end

    return false
end

local function farmLoop(token)
    while Settings.FarmEnabled and farmToken == token do
        local ok, items = pcall(findGifts)
        local root = getMyRoot()

        if not ok or #items == 0 or not root then
            task.wait(Settings.FarmRescan)
        else
            local start = root.Position

            table.sort(items, function(a, b)
                return (a.Root.Position - start).Magnitude
                    < (b.Root.Position - start).Magnitude
            end)

            for _, item in ipairs(items) do
                if not (Settings.FarmEnabled and farmToken == token) then
                    break
                end

                pcall(collectGift, item, token)
            end
        end

        task.wait()
    end
end

local function setFarm(value)
    Settings.FarmEnabled = value
    farmToken += 1

    if value then
        task.spawn(farmLoop, farmToken)
    end
end

--==================================================
-- UI OBSIDIAN (solo Farm Regalos)
--==================================================

local Window = Library:CreateWindow({
    Title = "MINI PRUEBA",
    Footer = "Farm Regalos",
    ToggleKeybind = Enum.KeyCode.RightControl,
    Center = true,
    AutoShow = true,
    NotifySide = "Right",
})

local Tab = Window:AddTab("Farm", "gift")
local FarmGroup = Tab:AddLeftGroupbox("Farm")

FarmGroup:AddToggle("FarmGifts", {
    Text = "Farm Regalos",
    Tooltip = "RIESGO DE BAN. Te teletransporta a cada regalo de la partida e interactua al instante. Te quedas donde estuvo el ultimo regalo.",
    Default = false,
    Callback = function(Value)
        setFarm(Value)
    end,
})

pcall(function()
    Library:OnUnload(function()
        setFarm(false)
    end)
end)

print("MINI PRUEBA (Farm Regalos) cargada.")
notify("Farm Regalos cargado.")
