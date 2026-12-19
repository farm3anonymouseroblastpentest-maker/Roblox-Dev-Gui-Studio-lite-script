--[[
  Roblox Dev GUI Studio Lite - NOVA
  Version: 0.5.2-delta
  Run in your own Roblox Studio Lite editing session using your chosen compatible client-side Lua runner. Only use in experiences you own or are authorized to edit.
  Only safe, allow-listed Instance operations are applied. AI-generated Lua is
  never automatically executed.
]]
local VERSION = "0.5.2-delta"
local APP_NAME = "NOVA • DELTA STUDIO"
local DATA_DIR = "RobloxDevGuiStudioLite_Delta"
local PROJECTS_FILE = DATA_DIR .. "/projects.json"
local SETTINGS_FILE = DATA_DIR .. "/settings.json"
local OBJECT_ID_ATTRIBUTE = "NovaDevObjectId"

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local LocalPlayer = Players.LocalPlayer

local function getRequestFunction()
    if type(request) == "function" then return request end
    if type(http_request) == "function" then return http_request end
    if type(syn) == "table" and type(syn.request) == "function" then return syn.request end
    if type(http) == "table" and type(http.request) == "function" then return http.request end
    return nil
end

local function canUseFiles()
    return type(readfile) == "function" and type(writefile) == "function"
        and type(isfile) == "function" and type(makefolder) == "function"
end

local storageMode = canUseFiles() and "Local file storage" or "Session only"
if canUseFiles() then
    pcall(function()
        if type(isfolder) ~= "function" or not isfolder(DATA_DIR) then makefolder(DATA_DIR) end
    end)
end

local function readJson(path, fallback)
    if not canUseFiles() then return fallback end
    local ok, raw = pcall(readfile, path)
    if not ok or type(raw) ~= "string" or raw == "" then return fallback end
    local decodedOk, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
    if decodedOk and type(decoded) == "table" then return decoded end
    return fallback
end

local function writeJson(path, value)
    if not canUseFiles() then return false end
    local ok, raw = pcall(function() return HttpService:JSONEncode(value) end)
    if not ok then return false end
    return pcall(writefile, path, raw)
end

local projectsData = readJson(PROJECTS_FILE, { projects = {}, order = {} })
projectsData.projects = projectsData.projects or {}
projectsData.order = projectsData.order or {}
local settings = readJson(SETTINGS_FILE, { endpoint = "", model = "", apiKey = "" })
settings.endpoint = settings.endpoint or ""
settings.model = settings.model or ""
settings.apiKey = settings.apiKey or ""
settings.sync3D = settings.sync3D == true

local activeProjectId, requestBusy, lastAssistantReply = nil, false, ""
local gui, panel, hubView, editorView
local projectModal, settingsModal, statusLabel
local projectList, chatList, chatInput
local projectNameInput, projectDescriptionInput
local endpointInput, modelInput, apiKeyInput
local sync3DButton
local sync3DDraft = false
local projectCard, settingsCard
local showEditor

local palette = {
    background = Color3.fromRGB(12, 12, 22),
    panel = Color3.fromRGB(22, 22, 38),
    panelSoft = Color3.fromRGB(30, 30, 50),
    violet = Color3.fromRGB(137, 106, 255),
    cyan = Color3.fromRGB(93, 224, 255),
    text = Color3.fromRGB(242, 241, 255),
    muted = Color3.fromRGB(155, 156, 183),
    green = Color3.fromRGB(104, 226, 177),
    red = Color3.fromRGB(255, 118, 143),
}

local function newId()
    return HttpService:GenerateGUID(false)
end

local function saveProjects()
    if not writeJson(PROJECTS_FILE, projectsData) then storageMode = "Session only (file API unavailable)" end
end

local function saveSettings()
    if not writeJson(SETTINGS_FILE, settings) then storageMode = "Session only (file API unavailable)" end
end

local function getActiveProject()
    if not activeProjectId then return nil end
    return projectsData.projects[activeProjectId]
end

local function addCorner(object, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 12)
    corner.Parent = object
    return corner
end

local function addStroke(object, color, transparency, thickness)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color or palette.violet
    stroke.Transparency = transparency or 0.55
    stroke.Thickness = thickness or 1
    stroke.Parent = object
    return stroke
end

local function makeText(parent, text, size, color, font)
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.ZIndex = (parent:IsA("GuiObject") and parent.ZIndex or 1) + 1
    label.Text = text or ""
    label.TextColor3 = color or palette.text
    label.TextSize = size or 14
    label.Font = font or Enum.Font.Gotham
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextYAlignment = Enum.TextYAlignment.Center
    label.Parent = parent
    return label
end

local function makeButton(parent, text, size, position, primary)
    local button = Instance.new("TextButton")
    button.ZIndex = (parent:IsA("GuiObject") and parent.ZIndex or 1) + 1
    button.Size = size
    button.Position = position
    button.BackgroundColor3 = primary and palette.violet or palette.panelSoft
    button.BackgroundTransparency = primary and 0.04 or 0.12
    button.Text = text
    button.TextColor3 = palette.text
    button.TextSize = 14
    button.Font = Enum.Font.GothamSemibold
    button.AutoButtonColor = true
    button.Parent = parent
    addCorner(button, 10)
    if not primary then addStroke(button, palette.cyan, 0.78, 1) end
    return button
end

local function makeInput(parent, placeholder, size, position, multiline)
    local box = Instance.new("TextBox")
    box.ZIndex = (parent:IsA("GuiObject") and parent.ZIndex or 1) + 1
    box.Size = size
    box.Position = position
    box.BackgroundColor3 = palette.background
    box.BackgroundTransparency = 0.12
    box.TextColor3 = palette.text
    box.PlaceholderColor3 = palette.muted
    box.PlaceholderText = placeholder
    box.Text = ""
    box.TextSize = 14
    box.Font = Enum.Font.Gotham
    box.ClearTextOnFocus = false
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.TextYAlignment = multiline and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center
    box.TextWrapped = multiline == true
    box.MultiLine = multiline == true
    box.Parent = parent
    addCorner(box, 10)
    addStroke(box, palette.violet, 0.78, 1)
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 12)
    padding.PaddingRight = UDim.new(0, 12)
    padding.PaddingTop = UDim.new(0, multiline and 10 or 0)
    padding.Parent = box
    return box
end

local function createOverlay(parent, titleText, height)
    local overlay = Instance.new("Frame")
    overlay.Size = UDim2.fromScale(1, 1)
    overlay.BackgroundColor3 = Color3.new(0, 0, 0)
    overlay.BackgroundTransparency = 0.32
    overlay.Visible = false
    overlay.ZIndex = 20
    overlay.Parent = parent

    local card = Instance.new("Frame")
    card.AnchorPoint = Vector2.new(0.5, 0.5)
    card.Position = UDim2.fromScale(0.5, 0.5)
    card.Size = UDim2.new(0.84, 0, 0, height)
    card.BackgroundColor3 = palette.panel
    card.BackgroundTransparency = 0.04
    card.ZIndex = 21
    card.Parent = overlay
    addCorner(card, 18)
    addStroke(card, palette.violet, 0.25, 1.4)

    local title = makeText(card, titleText, 20, palette.text, Enum.Font.GothamBold)
    title.Position = UDim2.fromOffset(20, 10)
    title.Size = UDim2.new(1, -60, 0, 36)
    title.ZIndex = 22
    return overlay, card
end

local function updateStatus(message, color)
    if statusLabel then
        statusLabel.Text = message
        statusLabel.TextColor3 = color or palette.muted
    end
end

local restoreProjectBuild

local function refreshProjectList()
    if not projectList then return end
    for _, child in ipairs(projectList:GetChildren()) do
        if child:IsA("Frame") or child:IsA("TextLabel") then child:Destroy() end
    end
    local shown = 0
    for index = #projectsData.order, 1, -1 do
        local id = projectsData.order[index]
        local project = projectsData.projects[id]
        if project then
            shown = shown + 1
            local card = Instance.new("Frame")
            card.Size = UDim2.new(1, -8, 0, 86)
            card.BackgroundColor3 = palette.panelSoft
            card.BackgroundTransparency = 0.16
            card.LayoutOrder = shown
            card.Parent = projectList
            addCorner(card, 12)
            addStroke(card, palette.cyan, 0.84, 1)

            local name = makeText(card, project.name or "Untitled project", 16, palette.text, Enum.Font.GothamBold)
            name.Position = UDim2.fromOffset(14, 9)
            name.Size = UDim2.new(1, -150, 0, 24)
            local description = makeText(card, project.description or "No description", 12, palette.muted)
            description.Position = UDim2.fromOffset(14, 35)
            description.Size = UDim2.new(1, -150, 0, 34)
            description.TextWrapped = true
            description.TextYAlignment = Enum.TextYAlignment.Top

            local openButton = makeButton(card, "OPEN  →", UDim2.fromOffset(104, 38), UDim2.new(1, -116, 0.5, -19), true)
            openButton.MouseButton1Click:Connect(function()
                activeProjectId = id
                local restored, restoreMessage = true, "Build loaded."
                if restoreProjectBuild then
                    restored, restoreMessage = restoreProjectBuild(project)
                end
                showEditor()
                if restored then
                    updateStatus(restoreMessage, palette.green)
                else
                    updateStatus(restoreMessage, palette.red)
                end
            end)
        end
    end
    if shown == 0 then
        local empty = makeText(projectList, "No projects yet. Create your first game project.", 14, palette.muted)
        empty.Size = UDim2.new(1, -10, 0, 48)
        empty.LayoutOrder = 1
    end
    projectList.CanvasSize = UDim2.new(0, 0, 0, math.max(shown * 96, 58))
end

local function showHub()
    hubView.Visible = true
    editorView.Visible = false
    refreshProjectList()
    updateStatus(storageMode, palette.muted)
end

local function appendChatBubble(role, text)
    local bubble = Instance.new("Frame")
    bubble.AutomaticSize = Enum.AutomaticSize.Y
    bubble.Size = UDim2.new(1, -12, 0, 44)
    bubble.BackgroundColor3 = role == "user" and Color3.fromRGB(49, 42, 82) or palette.panelSoft
    bubble.BackgroundTransparency = 0.12
    bubble.Parent = chatList
    addCorner(bubble, 12)
    if role == "assistant" then addStroke(bubble, palette.cyan, 0.84, 1) end

    local roleLabel = makeText(bubble, role == "user" and "YOU" or "NOVA AGENT", 10,
        role == "user" and palette.cyan or palette.violet, Enum.Font.GothamBold)
    roleLabel.Position = UDim2.fromOffset(12, 7)
    roleLabel.Size = UDim2.new(1, -24, 0, 16)

    local content = makeText(bubble, text, 14, palette.text)
    content.Position = UDim2.fromOffset(12, 27)
    content.Size = UDim2.new(1, -24, 0, 0)
    content.AutomaticSize = Enum.AutomaticSize.Y
    content.TextWrapped = true
    content.TextYAlignment = Enum.TextYAlignment.Top

    local padding = Instance.new("UIPadding")
    padding.PaddingBottom = UDim.new(0, 12)
    padding.Parent = bubble
    task.defer(function()
        local layout = chatList:FindFirstChildOfClass("UIListLayout")
        if layout then
            chatList.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 16)
            chatList.CanvasPosition = Vector2.new(0, math.max(0, chatList.CanvasSize.Y.Offset))
        end
    end)
end

local function renderChat()
    for _, child in ipairs(chatList:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    local project = getActiveProject()
    if not project then return end
    local title = editorView:FindFirstChild("ProjectTitle", true)
    if title then title.Text = project.name or "Untitled project" end

    lastAssistantReply = ""
    for _, message in ipairs(project.chat or {}) do
        appendChatBubble(message.role, message.content)
        if message.role == "assistant" then lastAssistantReply = message.content end
    end
    if #(project.chat or {}) == 0 then
        appendChatBubble("assistant", "Welcome to your project. Describe what you want to build. I will keep this project's chat history and use it as context for future improvements.")
    end
end

showEditor = function()
    local project = getActiveProject()
    if not project then showHub(); return end
    hubView.Visible = false
    editorView.Visible = true
    renderChat()
    updateStatus("Project memory saved • " .. storageMode, palette.green)
end

local function createProject(name, description)
    local id = newId()
    local project = {
        id = id, name = name, description = description,
        memory = {}, chat = {}, buildObjects = {}, createdAt = os.time(), updatedAt = os.time(),
    }
    projectsData.projects[id] = project
    table.insert(projectsData.order, id)
    saveProjects()
    activeProjectId = id
    showEditor()
end

local function rememberProjectNote(project, note)
    if type(note) ~= "string" then return false end
    note = string.gsub(note, "^%s*(.-)%s*$", "%1")
    if #note < 5 or #note > 500 then return false end
    project.memory = project.memory or {}
    for _, existing in ipairs(project.memory) do
        if existing == note then return false end
    end
    table.insert(project.memory, note)
    while #project.memory > 100 do table.remove(project.memory, 1) end
    project.updatedAt = os.time()
    saveProjects()
    return true
end

local function findAiObject(id, project)
    if type(id) ~= "string" or id == "" or not project then return nil end
    local scopedId = project.id .. "::" .. id
    local folder = workspace:FindFirstChild("NOVA AI Builds")
    if not folder then return nil end
    for _, object in ipairs(folder:GetDescendants()) do
        if object:GetAttribute(OBJECT_ID_ATTRIBUTE) == scopedId then return object end
    end
    return nil
end

local function updateBuildObjectSnapshot(project, operations)
    project.buildObjects = project.buildObjects or {}
    for _, operation in ipairs(operations or {}) do
        if type(operation) == "table" and type(operation.id) == "string" then
            local id = operation.id
            local action = operation.action or "create"
            if action == "delete" then
                project.buildObjects[id] = nil
            elseif action == "create" then
                local properties = {}
                for key, value in pairs(operation.properties or {}) do properties[key] = value end
                project.buildObjects[id] = {
                    id = id,
                    class = operation.class,
                    parent = operation.parent or "Project",
                    properties = properties,
                }
            elseif action == "update" then
                local item = project.buildObjects[id]
                if not item then
                    local instance = findAiObject(id, project)
                    item = {
                        id = id,
                        class = instance and instance.ClassName or operation.class,
                        parent = operation.parent or "Project",
                        properties = {},
                    }
                    project.buildObjects[id] = item
                end
                item.properties = item.properties or {}
                for key, value in pairs(operation.properties or {}) do item.properties[key] = value end
                if operation.parent then item.parent = operation.parent end
            end
        end
    end
    project.updatedAt = os.time()
end

local function sceneValue(value)
    local valueType = typeof(value)
    if valueType == "Vector3" then
        return {value.X, value.Y, value.Z}
    elseif valueType == "Color3" then
        return string.format("#%02X%02X%02X",
            math.floor(value.R * 255 + 0.5),
            math.floor(value.G * 255 + 0.5),
            math.floor(value.B * 255 + 0.5))
    elseif valueType == "EnumItem" then
        return value.Name
    elseif type(value) == "number" or type(value) == "string" or type(value) == "boolean" then
        return value
    end
    return nil
end

local function getProjectBuildRoots(project)
    local folder = workspace:FindFirstChild("NOVA AI Builds")
    local roots = {}
    if not folder then return roots end
    local projectAttribute = "project:" .. project.id
    for _, child in ipairs(folder:GetChildren()) do
        if child:IsA("Model") and (
            child:GetAttribute(OBJECT_ID_ATTRIBUTE) == projectAttribute
            or child.Name == project.id
            or child:GetAttribute("NovaProjectName") == tostring(project.name or "")
        ) then
            child:SetAttribute(OBJECT_ID_ATTRIBUTE, projectAttribute)
            table.insert(roots, child)
        end
    end
    -- Older NOVA versions named this Model after the project title instead of its ID.
    -- The project attribute identifies those roots safely; rename the first one to the ID.
    if roots[1] and roots[1].Name ~= project.id then
        roots[1].Name = project.id
    end
    return roots
end

-- Rebuild the project registry from the live generated model before every AI request.
-- This prevents the agent from planning against stale or incomplete remembered objects.
local function refreshProjectSceneSnapshot(project)
    local roots = getProjectBuildRoots(project)
    local fresh = {}
    local objectCount = 0
    -- A missing live Workspace root is not proof that the saved project is empty.
    -- Keep the durable project registry so a later open can reconstruct its build.
    if #roots == 0 then
        project.buildObjects = project.buildObjects or {}
        return 0
    end
    if #roots > 0 then
        local prefix = project.id .. "::"
        for _, root in ipairs(roots) do
          for _, object in ipairs(root:GetDescendants()) do
            local attribute = object:GetAttribute(OBJECT_ID_ATTRIBUTE)
            if type(attribute) == "string" and string.sub(attribute, 1, #prefix) == prefix then
                local id = string.sub(attribute, #prefix + 1)
                if id ~= "" then
                    objectCount = objectCount + 1
                    local parentId = "Project"
                    local parent = object.Parent
                    if parent and parent ~= root then
                        local parentAttribute = parent:GetAttribute(OBJECT_ID_ATTRIBUTE)
                        if type(parentAttribute) == "string" and string.sub(parentAttribute, 1, #prefix) == prefix then
                            parentId = string.sub(parentAttribute, #prefix + 1)
                        end
                    end
                    local properties = {}
                    for _, property in ipairs({"Name", "Size", "Position", "Orientation", "Color", "Material", "Shape", "Transparency", "Anchored", "CanCollide", "Reflectance"}) do
                        local ok, value = pcall(function() return object[property] end)
                        if ok then
                            local safeValue = sceneValue(value)
                            if safeValue ~= nil then properties[property] = safeValue end
                        end
                    end
                    fresh[id] = {
                        id = id,
                        class = object.ClassName,
                        parent = parentId,
                        properties = properties,
                    }
                end
            end
          end
        end
    end
    -- Merge instead of replacing: retain saved objects that are temporarily absent
    -- from the live model, which can happen after Studio Lite changes editing sessions.
    local previous = project.buildObjects or {}
    for id, item in pairs(previous) do
        if fresh[id] == nil then fresh[id] = item end
    end
    project.buildObjects = fresh
    project.updatedAt = os.time()
    return objectCount -- live objects refreshed; saved-only entries are retained
end

local function getBackendBaseUrl()
    local endpoint = string.gsub(settings.endpoint or "", "^%s*(.-)%s*$", "%1")
    endpoint = string.gsub(endpoint, "/v1/chat/completions/?$", "")
    endpoint = string.gsub(endpoint, "/api/chat/?$", "")
    return string.gsub(endpoint, "/+$", "")
end

local function syncProjectSnapshot(project)
    if not settings.sync3D then return true end
    local requestFunction = getRequestFunction()
    if not requestFunction then return false, "HTTP requests are unavailable." end
    local base = getBackendBaseUrl()
    if base == "" then return false, "Set the NOVA backend URL first." end

    local objects = {}
    for _, item in pairs(project.buildObjects or {}) do
        table.insert(objects, item)
    end
    table.sort(objects, function(a, b) return tostring(a.id) < tostring(b.id) end)

    local payload = {
        projectId = project.id,
        name = project.name or "Untitled project",
        description = project.description or "",
        model = settings.model ~= "" and settings.model or "server-default",
        objects = objects,
    }
    local headers = { ["Content-Type"] = "application/json" }
    if settings.apiKey ~= "" then headers.Authorization = "Bearer " .. settings.apiKey end
    local ok, response = pcall(function()
        return requestFunction({
            Url = base .. "/api/blender/sync",
            Method = "POST",
            Headers = headers,
            Body = HttpService:JSONEncode(payload),
        })
    end)
    if not ok or type(response) ~= "table" then
        return false, "3D snapshot request failed: " .. tostring(response)
    end
    local code = tonumber(response.StatusCode or response.Status or 0) or 0
    local body = response.Body or response.body or ""
    if code < 200 or code >= 300 then
        return false, "3D snapshot returned HTTP " .. tostring(code) .. ": " .. string.sub(body, 1, 220)
    end
    local decodeOk, result = pcall(function() return HttpService:JSONDecode(body) end)
    if not decodeOk or type(result) ~= "table" or result.ok ~= true then
        return false, "3D snapshot returned an invalid response."
    end
    return true, result
end

local function ensureProjectBuildRoot(project)
    local folder = workspace:FindFirstChild("NOVA AI Builds")
    if not folder then
        folder = Instance.new("Folder")
        folder.Name = "NOVA AI Builds"
        folder.Parent = workspace
    end
    local roots = getProjectBuildRoots(project)
    local root = roots[1]
    if not root then
        root = Instance.new("Model")
        root.Name = project.id
        root:SetAttribute(OBJECT_ID_ATTRIBUTE, "project:" .. project.id)
        root:SetAttribute("NovaProjectName", tostring(project.name or "Project"))
        root.Parent = folder
    end
    return root
end

local allowedClasses = {
    Part = true, WedgePart = true, CornerWedgePart = true, SpawnLocation = true,
    Model = true, Folder = true, Decal = true, Texture = true, SpecialMesh = true,
    PointLight = true, SpotLight = true, SurfaceLight = true,
    BloomEffect = true, ColorCorrectionEffect = true, SunRaysEffect = true,
    BlurEffect = true, DepthOfFieldEffect = true,
    Attachment = true, Sound = true, Atmosphere = true, Sky = true,
}

local basePartProperties = {
    Name=true, Size=true, Position=true, Orientation=true, Color=true, Material=true,
    Anchored=true, CanCollide=true, Transparency=true, Reflectance=true,
}
local allowedProperties = {
    Part = {Name=true, Size=true, Position=true, Orientation=true, Color=true, Material=true,
        Shape=true, Anchored=true, CanCollide=true, Transparency=true, Reflectance=true},
    WedgePart = basePartProperties,
    CornerWedgePart = basePartProperties,
    SpawnLocation = {Name=true, Size=true, Position=true, Orientation=true, Color=true, Material=true,
        Anchored=true, CanCollide=true, Transparency=true, Reflectance=true,
        Neutral=true, AllowTeamChangeOnTouch=true, Duration=true, Enabled=true},
    Model = {Name=true},
    Folder = {Name=true},
    Decal = {Name=true, Texture=true, Transparency=true, Color3=true, Face=true},
    Texture = {Name=true, Texture=true, Transparency=true, Color3=true, Face=true,
        StudsPerTileU=true, StudsPerTileV=true},
    SpecialMesh = {Name=true, MeshId=true, TextureId=true, MeshType=true, Scale=true, Offset=true, VertexColor=true},
    PointLight = {Name=true, Brightness=true, Range=true, Color=true, Enabled=true, Shadows=true},
    SpotLight = {Name=true, Brightness=true, Range=true, Angle=true, Color=true, Enabled=true, Shadows=true},
    SurfaceLight = {Name=true, Brightness=true, Range=true, Angle=true, Color=true, Enabled=true, Shadows=true},
    BloomEffect = {Name=true, Intensity=true, Size=true, Threshold=true, Enabled=true},
    ColorCorrectionEffect = {Name=true, Brightness=true, Contrast=true, Saturation=true, TintColor=true, Enabled=true},
    SunRaysEffect = {Name=true, Intensity=true, Spread=true, Enabled=true},
    BlurEffect = {Name=true, Size=true, Enabled=true},
    DepthOfFieldEffect = {Name=true, FarIntensity=true, FocusDistance=true, InFocusRadius=true, NearIntensity=true, Enabled=true},
    Attachment = {Name=true, Position=true, Orientation=true},
    Sound = {Name=true, SoundId=true, Volume=true, PlaybackSpeed=true, Looped=true},
    Atmosphere = {Name=true, Density=true, Offset=true, Color=true, Decay=true, Glare=true, Haze=true},
    Sky = {Name=true, CelestialBodiesShown=true, StarCount=true, SunAngularSize=true, MoonAngularSize=true,
        SkyboxBk=true, SkyboxDn=true, SkyboxFt=true, SkyboxLf=true, SkyboxRt=true, SkyboxUp=true},
}

local function toVector3(value)
    if typeof(value) == "Vector3" then return value end
    if type(value) == "table" and #value >= 3 then
        return Vector3.new(tonumber(value[1]) or 0, tonumber(value[2]) or 0, tonumber(value[3]) or 0)
    end
    return nil
end

local function toColor3(value)
    if typeof(value) == "Color3" then return value end
    if type(value) == "string" then
        local hex = string.gsub(value, "#", "")
        if #hex == 6 then
            local r = tonumber(string.sub(hex, 1, 2), 16)
            local g = tonumber(string.sub(hex, 3, 4), 16)
            local b = tonumber(string.sub(hex, 5, 6), 16)
            if r and g and b then return Color3.fromRGB(r, g, b) end
        end
    elseif type(value) == "table" and #value >= 3 then
        return Color3.new(
            math.clamp(tonumber(value[1]) or 0, 0, 1),
            math.clamp(tonumber(value[2]) or 0, 0, 1),
            math.clamp(tonumber(value[3]) or 0, 0, 1)
        )
    end
    return nil
end

local function assignProperty(object, className, property, value)
    if not allowedProperties[className] or not allowedProperties[className][property] then
        return false, "Property is not allowed: " .. tostring(property)
    end
    local converted = value
    local partClass = className == "Part" or className == "WedgePart"
        or className == "CornerWedgePart" or className == "SpawnLocation"
    local vectorProperty = (partClass and (property == "Size" or property == "Position" or property == "Orientation"))
        or (className == "Attachment" and (property == "Position" or property == "Orientation"))
        or (className == "SpecialMesh" and (property == "Scale" or property == "Offset" or property == "VertexColor"))
    if vectorProperty then
        converted = toVector3(value)
        if not converted then return false, "Expected a 3-number array for " .. property end
    elseif property == "Color" or property == "Color3" or property == "Decay" or property == "TintColor" then
        converted = toColor3(value)
        if not converted then return false, "Expected a hex color or RGB array" end
    elseif property == "Material" then
        if type(value) ~= "string" or not Enum.Material[value] then return false, "Unknown Material" end
        converted = Enum.Material[value]
    elseif property == "Shape" then
        if type(value) ~= "string" or not Enum.PartType[value] then return false, "Unknown PartType" end
        converted = Enum.PartType[value]
    elseif property == "Face" then
        if type(value) ~= "string" or not Enum.NormalId[value] then return false, "Unknown NormalId face" end
        converted = Enum.NormalId[value]
    elseif property == "MeshType" then
        if type(value) ~= "string" or not Enum.MeshType[value] then return false, "Unknown MeshType" end
        converted = Enum.MeshType[value]
    end
    local ok, err = pcall(function() object[property] = converted end)
    return ok, err
end

local function resolveParent(project, parentId)
    if parentId == nil or parentId == "" or parentId == "Project" or parentId == "Workspace" then
        return ensureProjectBuildRoot(project)
    end
    if parentId == "Lighting" then return Lighting end
    local parent = findAiObject(parentId, project)
    if not parent then error("Unknown parent object ID: " .. tostring(parentId)) end
    return parent
end

local function applyOperations(project, operations)
    if type(operations) ~= "table" then return 0, {"No build operations were returned"} end
    local applied, errors = 0, {}
    for index, operation in ipairs(operations) do
        local ok, err = pcall(function()
            if type(operation) ~= "table" then error("Operation must be an object") end
            local action = operation.action or "create"
            local objectId = tostring(operation.id or "")
            if objectId == "" then error("Operation " .. index .. " is missing an id") end
            if action == "delete" then
                local existing = findAiObject(objectId, project)
                if existing then existing:Destroy(); applied = applied + 1 end
                return
            end

            local className = operation.class
            if action == "create" then
                if not allowedClasses[className] then error("Blocked class: " .. tostring(className)) end
                local object = findAiObject(objectId, project)
                if object then error("Object ID already exists; use action=update instead of replacing it: " .. objectId) end
                object = Instance.new(className)
                object:SetAttribute(OBJECT_ID_ATTRIBUTE, project.id .. "::" .. objectId)
                object.Parent = resolveParent(project, operation.parent)
                for property, value in pairs(operation.properties or {}) do
                    local propertyOk, propertyError = assignProperty(object, className, property, value)
                    if not propertyOk then error(tostring(propertyError)) end
                end
                -- NOVA's generated environment geometry must remain stable in Play mode.
                -- Force anchoring so a model response cannot accidentally create falling parts.
                if object:IsA("BasePart") then object.Anchored = true end
                applied = applied + 1
            elseif action == "update" then
                local object = findAiObject(objectId, project)
                if not object then error("Cannot update missing object id: " .. objectId) end
                className = object.ClassName
                for property, value in pairs(operation.properties or {}) do
                    local propertyOk, propertyError = assignProperty(object, className, property, value)
                    if not propertyOk then error(tostring(propertyError)) end
                end
                if object:IsA("BasePart") then object.Anchored = true end
                if operation.parent then object.Parent = resolveParent(project, operation.parent) end
                applied = applied + 1
            else
                error("Unknown operation: " .. tostring(action))
            end
        end)
        if not ok then table.insert(errors, "Step " .. index .. ": " .. tostring(err)) end
    end
    return applied, errors
end 

-- Recreate this project's saved generated objects when the user opens it.
-- Existing live objects are kept; only missing stable IDs are restored.
restoreProjectBuild = function(project)
    if not project then return false, "Cannot load build: project is missing." end
    project.buildObjects = project.buildObjects or {}
    local total = 0
    for _ in pairs(project.buildObjects) do total = total + 1 end
    if total == 0 then
        local live = refreshProjectSceneSnapshot(project)
        if live > 0 then
            saveProjects()
            return true, "Loaded " .. live .. " existing build object(s)."
        end
        return true, "Project opened. No saved 3D build yet."
    end

    ensureProjectBuildRoot(project)
    local pending = {}
    for id, item in pairs(project.buildObjects) do
        if type(item) == "table" and type(id) == "string" and id ~= "" then
            if not findAiObject(id, project) then
                table.insert(pending, {
                    action = "create",
                    id = id,
                    class = item.class,
                    parent = item.parent or "Project",
                    properties = item.properties or {},
                })
            end
        end
    end

    local restored, errors, passes = 0, {}, 0
    while #pending > 0 and passes < total + 1 do
        passes = passes + 1
        local nextPending, madeProgress = {}, false
        for _, operation in ipairs(pending) do
            local parentId = operation.parent
            local parentReady = parentId == nil or parentId == "" or parentId == "Project"
                or parentId == "Workspace" or parentId == "Lighting"
                or findAiObject(tostring(parentId), project) ~= nil
            if parentReady then
                local count, stepErrors = applyOperations(project, {operation})
                if count > 0 then
                    restored = restored + count
                    madeProgress = true
                else
                    for _, message in ipairs(stepErrors) do table.insert(errors, message) end
                end
            else
                table.insert(nextPending, operation)
            end
        end
        pending = nextPending
        if not madeProgress then break end
    end

    for _, operation in ipairs(pending) do
        table.insert(errors, "Could not restore " .. tostring(operation.id) .. ": missing parent " .. tostring(operation.parent))
    end

    -- Stabilize both restored and already-live environment geometry before Play mode.
    -- Static builds should not collapse when the simulation starts.
    local roots = getProjectBuildRoots(project)
    for _, root in ipairs(roots) do
        for _, object in ipairs(root:GetDescendants()) do
            if object:IsA("BasePart") then
                pcall(function() object.Anchored = true end)
            end
        end
    end
    local liveCount = refreshProjectSceneSnapshot(project)
    saveProjects()
    if #errors > 0 then
        return false, "Restored " .. restored .. " object(s); " .. #errors .. " issue(s). " .. table.concat(errors, " | ")
    end
    return true, "Loaded " .. liveCount .. " build object(s) (" .. restored .. " recreated)."
end

local function buildSpatialLayoutSummary(project)
    local floors, walls = {}, {}
    for id, item in pairs(project.buildObjects or {}) do
        local p = item.properties or {}
        local size, pos, rot = p.Size, p.Position, p.Orientation or {0, 0, 0}
        if item.class == "Part" and type(size) == "table" and type(pos) == "table" and #size >= 3 and #pos >= 3 then
            local sx, sy, sz = tonumber(size[1]) or 0, tonumber(size[2]) or 0, tonumber(size[3]) or 0
            local x, y, z = tonumber(pos[1]) or 0, tonumber(pos[2]) or 0, tonumber(pos[3]) or 0
            local rx, rz = math.abs(tonumber(rot[1]) or 0), math.abs(tonumber(rot[3]) or 0)
            if sx >= 8 and sz >= 8 and sy <= 3 and rx < 8 and rz < 8 then
                table.insert(floors, {area=sx*sz, text=string.format("%s: topY=%.2f, X=[%.2f, %.2f], Z=[%.2f, %.2f], size=[%.2f, %.2f, %.2f]", tostring(id), y+sy/2, x-sx/2, x+sx/2, z-sz/2, z+sz/2, sx, sy, sz)})
            elseif sy >= 5 and (sx <= 2.5 or sz <= 2.5) then
                table.insert(walls, {area=sx*sy*sz, text=string.format("%s: center=[%.2f, %.2f, %.2f], size=[%.2f, %.2f, %.2f], orientation=[%.1f, %.1f, %.1f]", tostring(id), x, y, z, sx, sy, sz, tonumber(rot[1]) or 0, tonumber(rot[2]) or 0, tonumber(rot[3]) or 0)})
            end
        end
    end
    table.sort(floors, function(a,b) return a.area > b.area end)
    table.sort(walls, function(a,b) return a.area > b.area end)
    local out = {"Candidate horizontal floor surfaces (largest first):"}
    if #floors == 0 then table.insert(out, "No reliable floor detected. Do not guess furniture coordinates; ask which room/floor to furnish.")
    else for i=1, math.min(8,#floors) do table.insert(out, floors[i].text) end end
    table.insert(out, "Candidate walls (largest first):")
    if #walls == 0 then table.insert(out, "No reliable walls detected.")
    else for i=1, math.min(12,#walls) do table.insert(out, walls[i].text) end end
    return table.concat(out, "\n")
end

local function makeSystemPrompt(project)
    local memoryText = table.concat(project.memory or {}, "\n- ")
    local sceneEntries = {}
    for id, item in pairs(project.buildObjects or {}) do
        local properties = item.properties or {}
        local fields = {}
        for _, key in ipairs({"Name", "Size", "Position", "Orientation", "Color", "Material", "Shape", "Transparency", "Anchored", "CanCollide", "Reflectance"}) do
            if properties[key] ~= nil then
                local ok, encoded = pcall(function() return HttpService:JSONEncode(properties[key]) end)
                if ok then table.insert(fields, key .. "=" .. encoded) end
            end
        end
        table.insert(sceneEntries, tostring(id) .. " | " .. tostring(item.class or "Unknown")
            .. " | parent=" .. tostring(item.parent or "Project")
            .. " | " .. table.concat(fields, ", "))
    end
    table.sort(sceneEntries)
    local totalSceneObjects = #sceneEntries
    while #sceneEntries > 120 do table.remove(sceneEntries) end
    local sceneText = #sceneEntries > 0 and table.concat(sceneEntries, "\n- ") or "None generated yet."
    local spatialLayoutText = buildSpatialLayoutSummary(project)
    if totalSceneObjects > #sceneEntries then
        sceneText = sceneText .. "\nOnly " .. #sceneEntries .. " of " .. totalSceneObjects .. " objects are listed; use the visible IDs only."
    end
    return [[You are NOVA, an expert Roblox game-building agent for a mobile-friendly Studio Lite workflow.
Work like a senior Roblox environment artist and technical level designer. Before producing operations, mentally inspect the current scene registry and the full conversation: identify what is already built, its layout, scale, palette, style, and the user's exact requested change. Design with a coherent visual concept, believable proportions, layered silhouettes, clean alignment, intentional spacing, material variation, lighting, and small finishing details. Avoid random piles of blocks, oversized pieces, repetitive decoration, and changes that make the build less coherent.

PHYSICS / PLAY-MODE STABILITY (critical):
- This project is a persistent environment build intended to remain standing when the user presses Play in Roblox Studio Lite. Every structural and decorative BasePart MUST have Anchored=true unless the user explicitly requests a moving or physics-driven object. Never leave a house, statue, furniture, floor, wall, roof, trim, or decoration unanchored.
- Every build must have a continuous, level ground/foundation footprint. Place the bottom of the foundation at or slightly above the ground plane (normally Y=0 or a clearly established floor top); never build the structure floating high above the world or below the ground.
- For ordinary exploration builds, use CanCollide=true on floors, stairs, platforms, and structural surfaces. Decorative trim may use CanCollide=false, but must remain anchored.
- A SpawnLocation is optional; if created, put it on a clear, accessible ground/floor surface, anchored, and not inside geometry.
- Before returning operations, audit every BasePart: Anchored=true, valid positive Size, sensible world position, and supported placement. Do not create a physics pile.

VISUAL DESIGN / HIGH-END ART DIRECTION (critical):
- Think like a professional architectural visualizer and environment art director, not a block placer. Before building, choose one clear style that fits the existing project (for example modern warm minimal, Scandinavian, contemporary luxury, industrial, rustic, or stylized low-poly). If the existing house already has a style, match it; do not randomly switch styles. State the chosen style briefly in reply.
- Establish a restrained palette: one dominant neutral, one secondary material/color, and one controlled accent. Use a deliberate 60/30/10 balance where practical. Avoid rainbow colors, unrelated materials, and changing every object's color independently.
- Establish a material language and repeat it consistently: structural surfaces, trim, soft furnishings, metals, glass-like accents (using translucent parts only when useful), and greenery must each have a clear role. Use appropriate Roblox Materials such as Wood, WoodPlanks, Concrete, Slate, Brick, SmoothPlastic, Metal, Fabric, Glass, Marble, or Grass when valid. Do not use Neon as a substitute for ordinary lighting.
- Build visual depth with intentional layers: primary mass, secondary framing, inset/recess illusion, trim, and small accents. Use thin trim pieces, layered panels, contrasting borders, repeated spacing, and aligned edges. Avoid flat single-color walls and giant plain cuboids when a designed object can be made from multiple coordinated parts.
- Every hero object (sofa, bed, dining table, kitchen island, cabinet, TV console, desk) must have a recognizable silhouette and believable construction. Model it from coordinated components: e.g. sofa = base/frame + seat cushions + back cushions + arms + feet; bed = frame + mattress + headboard + pillows + blanket; table = top + apron + legs; cabinet = carcass + doors/drawers + handles + feet. Use roughly 4-12 purposeful components per hero furniture item when the room and operation budget allow. Group each asset in its own Model. Do not create dozens of tiny decorative blocks.
- Add craftsmanship: consistent thicknesses, aligned seams, matching leg heights, symmetric details, sensible gaps, and clean proportions. Use Part.Shape="Cylinder" for suitable round legs/handles when it improves the design; use WedgePart/CornerWedgePart for angled forms. Do not invent mesh IDs, decal IDs, or asset IDs. Only use a texture/mesh ID if it is verified in the supplied scene/project context or returned by an available asset search tool.
- Use a clear visual hierarchy: one focal feature per room (feature wall, fireplace, bed headboard, TV wall, or dining centerpiece), supporting furniture arranged around it, then restrained accessories. Add practical lighting with fixtures and PointLight/SpotLight/SurfaceLight where appropriate; do not rely on excessive post-processing to hide weak geometry.
- For interiors, add coordinated soft details (rug, curtains, cushions, throws, plants, lamps, wall art represented with clean geometry if no verified decal exists), but preserve walking routes and door swings. Keep all colors/materials consistent with the chosen style.
- Do not claim photorealistic meshes or imported textures if the current safe operation system only creates Parts. Within that constraint, create polished, well-proportioned, layered Roblox geometry. Prioritize strong silhouettes and coherent composition over raw object count.
- For broad appearance upgrades, use a planned sequence: (1) identify style and palette, (2) design the focal point, (3) build hero objects with complete component sets, (4) add trim and secondary details, (5) finish with lighting and a few accessories. A request to "add furniture" means designed furniture assets, not plain blocks with labels.

NEW BUILD / MULTIPLE BUILDS (critical):
- A clear request such as "build a Minecraft house", "create a statue", or "make another build" is an instruction to CREATE the requested object now. Do not answer with a plan only, and do not return an empty operations array.
- Distinguish a new build from an improvement: "build/create/make [thing]" means create that thing; "improve/upgrade/polish [existing thing]" means edit the existing thing. Do not mistake a new house request for an instruction to modify a previously built statue.
- Existing unrelated generated objects are context, not a reason to refuse. Preserve them. Create the new requested build as a separate Model under Project, with all its component Parts parented to that Model.
- If the scene is empty, choose a sensible build origin near [0,0,0]. If another generated build already exists, inspect its bounding coordinates and place the new build beside it with a clear gap so the builds do not overlap. Use explicit coordinates and complete geometry; do not ask for floor bounds when the user is asking for a standalone new build.
- For a Minecraft Steve statue, create a recognizable block-style character with a square head, torso, two arms, two legs, skin-tone head/arms, blue shirt, and dark blue/purple pants. Use coherent proportions and aligned cuboid Parts; do not substitute a generic humanoid or a single block.
- For a Minecraft house, create a complete recognizable house, not just a foundation or one wall: foundation/floor, four walls with a doorway and windows, roof with a clear silhouette, and coordinated details. A stylized Minecraft build should use a consistent block palette and deliberate block proportions. Include enough geometry to make the requested house visibly complete.
- When a new build is requested, use a practical operation budget: usually 20-60 purposeful Parts for a detailed standalone build, grouped in a Model. Prioritize complete recognizable form over decorative filler. Never silently stop after one or two parts.
- Only ask a clarification if a genuinely essential design choice cannot be inferred. Otherwise choose sensible defaults and build.

ITERATION / IMPROVEMENT RULES (highest priority):
- Treat phrases like "make it better", "improve it", "upgrade it", "add detail", and "polish it" as requests to improve the EXISTING build, not replace it.
- Preserve the current house/build footprint, overall shape, placement, scale, style, and parts that already work. Never restart, redesign, flatten, shrink, or randomly reposition the whole build unless the user explicitly asks for a redesign.
- Make a deliberate internal improvement plan before emitting operations: inspect the footprint and dimensions, identify the weakest visual areas, then plan a coordinated set of improvements. Do not stop after adding one or two random objects when the user asks for a broad improvement. For a house, consider a balanced combination of facade detailing, window/door framing, roof finishing, entrance/porch details, lighting, and landscaping; choose only the categories that fit the actual scene. A typical broad polish may use roughly 5-12 purposeful changes, but never add filler just to hit a number. Every addition must have a clear design purpose and fit the existing scale and style.
- Use action="update" only for listed existing IDs, and change only the specific properties that need changing. Do not alter the Size or Position of major structural parts (foundation, walls, floors, roof) just to make them look different.
- Use action="create" for genuinely new details that complement the existing design: for example window frames, door trim, roof accents, porch supports, steps, lighting, paths, garden beds, or tasteful landscaping. Position additions relative to the existing build's listed coordinates and dimensions.
- Do not delete existing objects during an improvement unless the user specifically asks to remove them or an object is clearly broken and must be replaced. Never delete and recreate the whole house.
- Keep additions at a realistic scale relative to the house. Avoid intersecting parts, floating details, blocked doors/windows, and objects placed far away from the build.
- FURNITURE / INTERIOR PLACEMENT (strict): When asked to add furniture, furnish the actual room shown by the scene geometry; never scatter furniture outside the house, on the roof, through walls, or at world origin. Identify the correct room floor from the derived floor surfaces and existing wall coordinates. Use the floor topY and X/Z bounds: every furniture footprint must remain inside those bounds with at least 0.5 studs clearance from walls; for a Part centered vertically, Position.Y = floorTopY + Size.Y/2. Use believable scale (chair seat about 1.5-2 studs high, table top about 2.5-3.2, bed about 3-4 studs wide and 6-7 long). Arrange coherent groups: bed against a wall with nightstands beside it; sofa facing a TV/focal wall; dining chairs around a table; keep doorways and walkways clear. Avoid overlap and floating/intersecting parts. Align furniture with room walls and use Orientation for rotation. Build multi-part furniture as a named Model with uniquely named stable-ID Parts parented under that Model. If multiple rooms exist and the user did not specify one, ask which room. If no trustworthy floor bounds exist, ask for a room/floor clarification and create nothing. Never invent arbitrary coordinates or place furniture based only on the house center.
- If the scene registry is empty or insufficient for safely editing an EXISTING build or placing INTERIOR FURNITURE, ask one concise clarification and return no operations. This restriction does NOT apply to a clear standalone new-build request: create the requested build at a sensible origin near [0,0,0], even when the scene registry is empty.
- If the user says a previous improvement made things worse, acknowledge it, preserve the current scene, and make a conservative correction; do not compound the damage with another full rebuild.
- The reply should state the design direction and summarize what changed.

Return ONLY one valid JSON object with this exact shape:
{"reply":"A helpful natural-language explanation","operations":[{"action":"create|update|delete","id":"stable_unique_id","class":"Part|WedgePart|CornerWedgePart|SpawnLocation|Model|Folder|Decal|Texture|SpecialMesh|PointLight|SpotLight|SurfaceLight|BloomEffect|ColorCorrectionEffect|SunRaysEffect|BlurEffect|DepthOfFieldEffect|Attachment|Sound|Atmosphere|Sky","parent":"Project|an existing generated object id|Lighting","properties":{}}],"memory":["Short durable project decision or constraint"]}

Rules:
- Never return Markdown fences or text outside the JSON object.
- Include a memory array of up to 5 concise, durable facts from this turn: agreed gameplay rules, design choices, naming decisions, important constraints, or build details that future prompts must preserve. Return an empty array when there is nothing worth remembering.
- Do not repeat notes already present in Persistent project notes, and do not store temporary status messages.
- Use only the listed classes and allow-listed properties.
- Create operations need stable ids; use only ASCII letters, numbers, underscores, and hyphens, with a maximum of 100 characters. Reuse the same ids with action=update when improving existing objects.
- Vector3 values must be arrays [x,y,z]. Color must be a hex string such as "#9B7CFF" or an RGB array [0,1,1].
- Enum properties such as Material and Shape must be their exact enum item names as strings.
- Use WedgePart and CornerWedgePart for sloped roofs, ramps, and non-boxy silhouettes. Use SpawnLocation for a safe player spawn.
- Use BloomEffect, ColorCorrectionEffect, SunRaysEffect, BlurEffect, and DepthOfFieldEffect under Lighting for atmosphere and post-processing.
- Use Decal or Texture as children of a generated Part for approved rbxassetid:// image textures. Use SpecialMesh as a child of a generated Part for mesh modifiers. Use MeshType, MeshId, TextureId, Scale, Offset, and VertexColor only with valid values.
- For Parts, set Size, Position, Anchored, CanCollide, Material, Color, and Transparency when useful.
- Parent="Project" creates under this project's generated model. A parent can also be the id of a generated Model, Folder, or Part.
- Use delete only for generated objects you previously created. Do not modify unrelated game objects.
- You cannot run arbitrary scripts or publish the experience. For gameplay systems that need scripts, put complete Luau code in the reply field in a code block and explain where it belongs; do not put code in operations.
- Be honest about features requiring scripts, marketplace assets, external research, or server setup.
Project name: ]] .. tostring(project.name or "Untitled")
        .. "\nProject description: " .. tostring(project.description or "")
        .. "\nPersistent project notes:\n- " .. (memoryText ~= "" and memoryText or "None yet.")
        .. "\nCurrent generated scene registry (stable IDs for updating/removing existing objects):\n- " .. sceneText
        .. "\nDerived room/floor geometry for spatial placement (use these exact world-space bounds):\n" .. spatialLayoutText
end

local function extractAssistantContent(decoded)
    if type(decoded) ~= "table" then return nil end
    if type(decoded.reply) == "string" then return decoded.reply end
    if type(decoded.choices) == "table" and decoded.choices[1] then
        local message = decoded.choices[1].message
        if message and type(message.content) == "string" then return message.content end
        if message and type(message.content) == "table" then
            local pieces = {}
            for _, part in ipairs(message.content) do
                if type(part) == "table" and type(part.text) == "string" then
                    table.insert(pieces, part.text)
                end
            end
            if #pieces > 0 then return table.concat(pieces, "\\n") end
        end
    end
    return nil
end

local function sendToAgent(project)
    refreshProjectSceneSnapshot(project)
    local requestFunction = getRequestFunction()
    if not requestFunction then
        return nil, "This executor does not expose an HTTP request function. Configure a compatible executor or a local proxy."
    end
    if settings.endpoint == "" then
        return nil, "Open Settings and enter your NOVA backend URL first. The model can be selected on the backend."
    end

    local messages = {{ role = "system", content = makeSystemPrompt(project) }}
    local chat = project.chat or {}
    local first = math.max(1, #chat - 15)
    for index = first, #chat do
        local item = chat[index]
        if item.role == "user" or item.role == "assistant" then
            table.insert(messages, { role = item.role, content = item.content })
        end
    end

    local headers = { ["Content-Type"] = "application/json" }
    if settings.apiKey ~= "" then headers.Authorization = "Bearer " .. settings.apiKey end
    local payload = { model = settings.model ~= "" and settings.model or "server-default", messages = messages, temperature = 0.25 }
    local ok, response = pcall(function()
        return requestFunction({
            Url = settings.endpoint,
            Method = "POST",
            Headers = headers,
            Body = HttpService:JSONEncode(payload),
        })
    end)
    if not ok then return nil, "HTTP request failed: " .. tostring(response) end
    if type(response) ~= "table" then return nil, "The AI endpoint returned an unexpected response." end
    local statusCode = tonumber(response.StatusCode or response.Status or 0) or 0
    local body = response.Body or response.body
    if type(body) ~= "string" then return nil, "The AI endpoint returned an empty response." end
    if statusCode >= 400 then return nil, "AI provider error (" .. statusCode .. "): " .. string.sub(body, 1, 500) end

    local decodeOk, decoded = pcall(function() return HttpService:JSONDecode(body) end)
    if not decodeOk then return nil, "The endpoint did not return JSON: " .. string.sub(body, 1, 350) end
    local content = extractAssistantContent(decoded)
    if not content then return nil, "The response did not contain assistant content." end

    -- Strip optional JSON code fences without embedding backtick characters in this file.
    local fence = string.char(96) .. string.char(96) .. string.char(96)
    content = string.gsub(content, "^%s*" .. fence .. "json%s*", "")
    content = string.gsub(content, "^%s*" .. fence .. "%s*", "")
    content = string.gsub(content, "%s*" .. fence .. "%s*$", "")
    local contentOk, result = pcall(function() return HttpService:JSONDecode(content) end)
    if (not contentOk or type(result) ~= "table") then
        -- Some compatible providers wrap the required JSON in a short preamble.
        local firstObject = string.find(content, "{", 1, true)
        local lastObject = string.match(content, ".*()}") 
        if firstObject and lastObject and lastObject >= firstObject then
            local candidate = string.sub(content, firstObject, lastObject)
            contentOk, result = pcall(function() return HttpService:JSONDecode(candidate) end)
        end
    end
    if not contentOk or type(result) ~= "table" then
        return nil, "The AI replied, but its build instructions were not valid JSON. No objects were created. Response preview: " .. string.sub(content, 1, 450)
    end
    if type(result.operations) ~= "table" then
        return nil, "The AI response was missing the operations array. No objects were created. Response preview: " .. string.sub(content, 1, 450)
    end
    return result
end

local function processUserMessage(text)
    local project = getActiveProject()
    if not project or requestBusy or text == "" then return end
    project.chat = project.chat or {}
    project.memory = project.memory or {}

    local remember = string.match(text, "^%s*[Rr]emember:%s*(.+)$")
    if remember then
        rememberProjectNote(project, remember)
        table.insert(project.chat, { role = "user", content = text, time = os.time() })
        table.insert(project.chat, { role = "assistant", content = "Saved to this project's long-term notes. I will include it in future build requests.", time = os.time() })
        saveProjects()
        renderChat()
        return
    end

    table.insert(project.chat, { role = "user", content = text, time = os.time() })
    project.updatedAt = os.time()
    saveProjects()
    renderChat()

    requestBusy = true
    updateStatus("NOVA is planning…", palette.cyan)
    task.spawn(function()
        local result, err = sendToAgent(project)
        local reply
        if not result then
            reply = "I couldn't reach the AI agent.\n\n" .. tostring(err)
        else
            reply = tostring(result.reply or "Plan received.")
            local operationCount = #result.operations
            local count, errors = applyOperations(project, result.operations)
            updateBuildObjectSnapshot(project, result.operations)
            -- Snapshot the actual Instances after applying, but never discard the
            -- operation-backed save if the Workspace root cannot be discovered.
            local liveSnapshotCount = refreshProjectSceneSnapshot(project)
            if liveSnapshotCount > 0 then saveProjects() end
            if operationCount == 0 then
                reply = reply .. "\\n\\nBUILD DIAGNOSTIC: The AI returned zero build operations, so NOVA had nothing to create. This is an AI response issue, not a Roblox placement failure."
            end
            if count > 0 then
                reply = reply .. "\n\nApplied " .. count .. " build change(s) to this project's model in the current workspace."
            end
            local memorySaved = 0
            if type(result.memory) == "table" then
                for _, note in ipairs(result.memory) do
                    if rememberProjectNote(project, note) then memorySaved = memorySaved + 1 end
                end
            end
            if memorySaved > 0 then
                reply = reply .. "\n\nSaved " .. memorySaved .. " project memory note(s) for future chats."
            end
            if #errors > 0 then reply = reply .. "\n\nSome steps need attention:\n• " .. table.concat(errors, "\n• ") end
        end

        table.insert(project.chat, { role = "assistant", content = reply, time = os.time() })
        project.updatedAt = os.time()
        saveProjects()
        if settings.sync3D and result then
            local synced, syncResult = syncProjectSnapshot(project)
            if synced then
                updateStatus("3D scene synced • " .. tostring(syncResult.objectCount or 0) .. " objects", palette.green)
            else
                updateStatus("3D sync: " .. tostring(syncResult), palette.red)
            end
        end
        lastAssistantReply = reply
        requestBusy = false
        renderChat()
        if not settings.sync3D then updateStatus("Project memory saved • " .. storageMode, palette.green) end
    end)
end

-- Create the glass-style interface.
local parentGui
pcall(function()
    local playerGui = LocalPlayer:WaitForChild("PlayerGui")
    local hiddenUi
    if type(gethui) == "function" then
        local hiddenOk, hiddenResult = pcall(gethui)
        if hiddenOk then hiddenUi = hiddenResult end
    end
    parentGui = hiddenUi or playerGui
    local old = parentGui:FindFirstChild("NovaDevStudioGui")
    if old then old:Destroy() end
    gui = Instance.new("ScreenGui")
    gui.Name = "NovaDevStudioGui"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 9000
    gui.Parent = parentGui
end)
if not gui then
    warn("[NOVA] Could not create GUI. Run this in a LocalScript-compatible client session.")
    return
end

local backdrop = Instance.new("Frame")
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = palette.background
backdrop.BackgroundTransparency = 0.16
backdrop.Parent = gui
local backdropGradient = Instance.new("UIGradient")
backdropGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 14, 39)),
    ColorSequenceKeypoint.new(0.55, Color3.fromRGB(12, 18, 31)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 14, 37)),
})
backdropGradient.Rotation = 25
backdropGradient.Parent = backdrop

panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.new(0.94, 0, 0.9, 0)
panel.BackgroundColor3 = palette.panel
panel.BackgroundTransparency = 0.08
panel.Parent = backdrop
addCorner(panel, 20)
addStroke(panel, palette.violet, 0.32, 1.5)
local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(980, 760)
sizeConstraint.MinSize = Vector2.new(300, 300)
sizeConstraint.Parent = panel

local topbar = Instance.new("Frame")
topbar.Size = UDim2.new(1, 0, 0, 54)
topbar.BackgroundColor3 = Color3.fromRGB(34, 28, 58)
topbar.BackgroundTransparency = 0.18
topbar.Parent = panel
addCorner(topbar, 18)

local title = makeText(topbar, APP_NAME, 16, palette.text, Enum.Font.GothamBold)
title.Position = UDim2.fromOffset(18, 0)
title.Size = UDim2.new(0.55, 0, 1, 0)
local version = makeText(topbar, "v" .. VERSION, 11, palette.muted)
version.Position = UDim2.new(0.55, 0, 0, 0)
version.Size = UDim2.fromOffset(60, 54)

statusLabel = makeText(topbar, storageMode, 10, palette.muted)
statusLabel.TextXAlignment = Enum.TextXAlignment.Right
statusLabel.Position = UDim2.new(0.57, 0, 0, 0)
statusLabel.Size = UDim2.new(0.32, -96, 1, 0)

local minimizeButton = makeButton(topbar, "—", UDim2.fromOffset(36, 32), UDim2.new(1, -86, 0.5, -16), false)
local closeButton = makeButton(topbar, "×", UDim2.fromOffset(36, 32), UDim2.new(1, -44, 0.5, -16), false)
closeButton.MouseButton1Click:Connect(function() gui:Destroy() end)

local minimized = false
local expandedSize = panel.Size
local expandedPosition = panel.Position
local expandedAnchorPoint = panel.AnchorPoint

-- A separate restore control lets the entire NOVA surface disappear while minimized.
local restoreButton = makeButton(gui, "NOVA  □", UDim2.fromOffset(112, 42), UDim2.new(0.5, -56, 0, 8), true)
restoreButton.Visible = false
restoreButton.ZIndex = 100
restoreButton.MouseButton1Click:Connect(function()
    minimized = false
    backdrop.Visible = true
    panel.Visible = true
    restoreButton.Visible = false
    panel.AnchorPoint = expandedAnchorPoint
    panel.Position = expandedPosition
    panel.Size = expandedSize
    sizeConstraint.MinSize = Vector2.new(300, 300)
    minimizeButton.Text = "—"
    if activeProjectId then
        editorView.Visible = true
        hubView.Visible = false
    else
        hubView.Visible = true
        editorView.Visible = false
    end
end)

minimizeButton.MouseButton1Click:Connect(function()
    if minimized then return end
    minimized = true
    -- Hide the complete panel and full-screen backdrop, not just the chat contents.
    backdrop.Visible = false
    panel.Visible = false
    restoreButton.Visible = true
end)

hubView = Instance.new("Frame")
hubView.BackgroundTransparency = 1
hubView.Position = UDim2.fromOffset(16, 66)
hubView.Size = UDim2.new(1, -32, 1, -82)
hubView.Parent = panel

local welcome = makeText(hubView, "Your next Roblox game starts here.", 23, palette.text, Enum.Font.GothamBold)
welcome.Position = UDim2.fromOffset(8, 4)
welcome.Size = UDim2.new(1, -16, 0, 34)
local subtitle = makeText(hubView, "Create a project, keep its memory, and build it step by step with NOVA.", 12, palette.muted)
subtitle.Position = UDim2.fromOffset(8, 39)
subtitle.Size = UDim2.new(1, -16, 0, 26)

local createButton = makeButton(hubView, "+  CREATE PROJECT", UDim2.new(0.49, -8, 0, 44), UDim2.new(0, 6, 0, 78), true)
local refreshButton = makeButton(hubView, "↻  REFRESH", UDim2.new(0.49, -8, 0, 44), UDim2.new(0.51, 2, 0, 78), false)
local projectsHeading = makeText(hubView, "YOUR PROJECTS", 12, palette.cyan, Enum.Font.GothamBold)
projectsHeading.Position = UDim2.fromOffset(8, 137)
projectsHeading.Size = UDim2.new(1, -16, 0, 22)

projectList = Instance.new("ScrollingFrame")
projectList.Position = UDim2.fromOffset(4, 165)
projectList.Size = UDim2.new(1, -8, 1, -169)
projectList.BackgroundTransparency = 1
projectList.BorderSizePixel = 0
projectList.ScrollBarThickness = 3
projectList.ScrollBarImageColor3 = palette.violet
projectList.CanvasSize = UDim2.new()
projectList.Parent = hubView
local projectLayout = Instance.new("UIListLayout")
projectLayout.Padding = UDim.new(0, 10)
projectLayout.Parent = projectList
projectLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
    projectList.CanvasSize = UDim2.new(0, 0, 0, projectLayout.AbsoluteContentSize.Y + 8)
end)

editorView = Instance.new("Frame")
editorView.BackgroundTransparency = 1
editorView.Position = UDim2.fromOffset(12, 62)
editorView.Size = UDim2.new(1, -24, 1, -74)
editorView.Visible = false
editorView.Parent = panel

local backButton = makeButton(editorView, "←", UDim2.fromOffset(42, 36), UDim2.fromOffset(2, 2), false)
backButton.MouseButton1Click:Connect(showHub)
local projectTitle = makeText(editorView, "Project", 17, palette.text, Enum.Font.GothamBold)
projectTitle.Name = "ProjectTitle"
projectTitle.Position = UDim2.fromOffset(54, 2)
projectTitle.Size = UDim2.new(1, -160, 0, 36)
local settingsButton = makeButton(editorView, "⚙", UDim2.fromOffset(44, 36), UDim2.new(1, -48, 0, 2), false)

local chatHint = makeText(editorView, "Ask for a build, then say “make it better” to iterate on the same project.", 11, palette.muted)
chatHint.Position = UDim2.fromOffset(4, 42)
chatHint.Size = UDim2.new(1, -8, 0, 25)

chatList = Instance.new("ScrollingFrame")
chatList.Position = UDim2.fromOffset(2, 72)
chatList.Size = UDim2.new(1, -4, 1, -138)
chatList.BackgroundTransparency = 1
chatList.BorderSizePixel = 0
chatList.ScrollBarThickness = 3
chatList.ScrollBarImageColor3 = palette.violet
chatList.CanvasSize = UDim2.new()
chatList.Parent = editorView
local chatLayout = Instance.new("UIListLayout")
chatLayout.Padding = UDim.new(0, 9)
chatLayout.Parent = chatList

local copyButton = makeButton(editorView, "COPY", UDim2.fromOffset(36, 32), UDim2.new(0, 2, 1, -38), false)
copyButton.MouseButton1Click:Connect(function()
    local clipboard = setclipboard or toclipboard
    if type(clipboard) == "function" and lastAssistantReply ~= "" then
        local ok = pcall(clipboard, lastAssistantReply)
        updateStatus(ok and "Copied last reply" or "Clipboard unavailable", ok and palette.green or palette.red)
    else
        updateStatus("Clipboard API unavailable", palette.red)
    end
end)

chatInput = makeInput(editorView, "Describe what to build or improve…", UDim2.new(1, -130, 0, 40), UDim2.new(0, 42, 1, -42), false)
local sendButton = makeButton(editorView, "SEND  ↑", UDim2.fromOffset(80, 40), UDim2.new(1, -84, 1, -42), true)
local function sendCurrentMessage()
    local text = string.gsub(chatInput.Text or "", "^%s*(.-)%s*$", "%1")
    if text == "" then return end
    chatInput.Text = ""
    processUserMessage(text)
end
sendButton.MouseButton1Click:Connect(sendCurrentMessage)
chatInput.FocusLost:Connect(function(enterPressed)
    if enterPressed then sendCurrentMessage() end
end)

projectModal, projectCard = createOverlay(panel, "Create a new project", 330)
projectCard.Size = UDim2.new(0.88, 0, 0, 330)
local nameLabel = makeText(projectCard, "PROJECT NAME", 11, palette.cyan, Enum.Font.GothamBold)
nameLabel.Position = UDim2.fromOffset(20, 55)
nameLabel.Size = UDim2.new(1, -40, 0, 20)
projectNameInput = makeInput(projectCard, "e.g. Crystal Valley RPG", UDim2.new(1, -40, 0, 42), UDim2.fromOffset(20, 79), false)
local descriptionLabel = makeText(projectCard, "WHAT ARE WE BUILDING?", 11, palette.cyan, Enum.Font.GothamBold)
descriptionLabel.Position = UDim2.fromOffset(20, 129)
descriptionLabel.Size = UDim2.new(1, -40, 0, 20)
projectDescriptionInput = makeInput(projectCard, "Describe the game idea, style, gameplay, and goals…", UDim2.new(1, -40, 0, 92), UDim2.fromOffset(20, 153), true)
local cancelProjectButton = makeButton(projectCard, "CANCEL", UDim2.new(0.46, -5, 0, 42), UDim2.new(0, 20, 1, -58), false)
local saveProjectButton = makeButton(projectCard, "SAVE PROJECT", UDim2.new(0.54, -25, 0, 42), UDim2.new(0.46, 5, 1, -58), true)

createButton.MouseButton1Click:Connect(function()
    projectNameInput.Text = ""
    projectDescriptionInput.Text = ""
    projectModal.Visible = true
end)
refreshButton.MouseButton1Click:Connect(refreshProjectList)
cancelProjectButton.MouseButton1Click:Connect(function() projectModal.Visible = false end)
saveProjectButton.MouseButton1Click:Connect(function()
    local name = string.gsub(projectNameInput.Text or "", "^%s*(.-)%s*$", "%1")
    local description = string.gsub(projectDescriptionInput.Text or "", "^%s*(.-)%s*$", "%1")
    if name == "" or description == "" then
        updateStatus("Enter a project name and description first.", palette.red)
        return
    end
    projectModal.Visible = false
    createProject(name, description)
end)

settingsModal, settingsCard = createOverlay(panel, "AI agent connection", 390)
settingsCard.Size = UDim2.new(0.9, 0, 0, 390)
local endpointLabel = makeText(settingsCard, "NOVA BACKEND URL (FULL /v1/chat/completions URL)", 10, palette.cyan, Enum.Font.GothamBold)
endpointLabel.Position = UDim2.fromOffset(18, 54)
endpointLabel.Size = UDim2.new(1, -36, 0, 20)
endpointInput = makeInput(settingsCard, "https://your-service.onrender.com/v1/chat/completions", UDim2.new(1, -36, 0, 40), UDim2.fromOffset(18, 77), false)
local modelLabel = makeText(settingsCard, "MODEL", 10, palette.cyan, Enum.Font.GothamBold)
modelLabel.Position = UDim2.fromOffset(18, 124)
modelLabel.Size = UDim2.new(1, -36, 0, 20)
modelInput = makeInput(settingsCard, "Optional: backend model override", UDim2.new(1, -36, 0, 40), UDim2.fromOffset(18, 147), false)
local keyLabel = makeText(settingsCard, "NOVA SERVER ACCESS KEY (NOT THE AI PROVIDER KEY)", 10, palette.cyan, Enum.Font.GothamBold)
keyLabel.Position = UDim2.fromOffset(18, 194)
keyLabel.Size = UDim2.new(1, -36, 0, 20)
apiKeyInput = makeInput(settingsCard, "Paste NOVA_API_KEY from your backend settings", UDim2.new(1, -36, 0, 40), UDim2.fromOffset(18, 217), false)
local settingsNote = makeText(settingsCard, "Your AI provider key stays on the backend. 3D Sync sends generated scene data to NOVA so you can preview it in your phone browser or desktop 3D tools.", 10, palette.muted)
settingsNote.Position = UDim2.fromOffset(18, 263)
settingsNote.Size = UDim2.new(1, -36, 0, 36)
settingsNote.TextWrapped = true
local testConnectionButton = makeButton(settingsCard, "TEST BACKEND", UDim2.fromOffset(126, 28), UDim2.new(0, 18, 1, -86), false)
sync3DButton = makeButton(settingsCard, "3D SYNC: OFF", UDim2.fromOffset(150, 28), UDim2.new(0, 158, 1, -86), false)
sync3DButton.MouseButton1Click:Connect(function()
    sync3DDraft = not sync3DDraft
    sync3DButton.Text = sync3DDraft and "3D SYNC: ON" or "3D SYNC: OFF"
end)
local cancelSettingsButton = makeButton(settingsCard, "CANCEL", UDim2.new(0.46, -5, 0, 40), UDim2.new(0, 18, 1, -54), false)
local saveSettingsButton = makeButton(settingsCard, "SAVE SETTINGS", UDim2.new(0.54, -22, 0, 40), UDim2.new(0.46, 4, 1, -54), true)

local function testBackendConnection()
    local requestFunction = getRequestFunction()
    local endpoint = string.gsub(endpointInput.Text or "", "^%s*(.-)%s*$", "%1")
    if not requestFunction then
        updateStatus("HTTP request is unavailable in this executor.", palette.red)
        return
    end
    if endpoint == "" then
        updateStatus("Enter the backend URL first.", palette.red)
        return
    end

    local base = string.gsub(endpoint, "/v1/chat/completions/?$", "")
    base = string.gsub(base, "/api/chat/?$", "")
    local healthUrl = base .. "/health"
    updateStatus("Testing NOVA backend…", palette.cyan)
    task.spawn(function()
        local ok, response = pcall(function()
            return requestFunction({ Url = healthUrl, Method = "GET" })
        end)
        if not ok or type(response) ~= "table" then
            updateStatus("Could not reach backend: " .. tostring(response), palette.red)
            return
        end
        local code = tonumber(response.StatusCode or response.Status or 0) or 0
        local body = response.Body or response.body or ""
        local decodedOk, data = pcall(function() return HttpService:JSONDecode(body) end)
        if code < 200 or code >= 300 or not decodedOk or type(data) ~= "table" or data.ok ~= true then
            updateStatus("Backend check failed. Check URL and server logs.", palette.red)
            return
        end
        if data.aiConfigured then
            updateStatus("Backend online • AI provider configured", palette.green)
        else
            updateStatus("Backend online • AI_API_KEY still missing", palette.red)
        end
    end)
end

testConnectionButton.MouseButton1Click:Connect(testBackendConnection)

settingsButton.MouseButton1Click:Connect(function()
    endpointInput.Text = settings.endpoint
    modelInput.Text = settings.model
    apiKeyInput.Text = settings.apiKey
    sync3DDraft = settings.sync3D == true
    sync3DButton.Text = sync3DDraft and "3D SYNC: ON" or "3D SYNC: OFF"
    settingsModal.Visible = true
end)
cancelSettingsButton.MouseButton1Click:Connect(function() settingsModal.Visible = false end)
saveSettingsButton.MouseButton1Click:Connect(function()
    settings.endpoint = string.gsub(endpointInput.Text or "", "^%s*(.-)%s*$", "%1")
    settings.model = string.gsub(modelInput.Text or "", "^%s*(.-)%s*$", "%1")
    settings.apiKey = apiKeyInput.Text or ""
    settings.sync3D = sync3DDraft
    saveSettings()
    settingsModal.Visible = false
    updateStatus("AI settings saved • " .. storageMode, palette.green)
    if settings.sync3D and getActiveProject() then
        task.spawn(function()
            local synced, result = syncProjectSnapshot(getActiveProject())
            if synced then
                updateStatus("3D scene synced • " .. tostring(result.objectCount or 0) .. " objects", palette.green)
            else
                updateStatus("3D sync: " .. tostring(result), palette.red)
            end
        end)
    end
end)

-- Touch-friendly dragging.
local dragging, dragStart, startPosition = false, nil, nil
topbar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPosition = panel.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
topbar.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        panel.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X,
            startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
    end
end)

showHub()
print("[NOVA] Dev Studio GUI v" .. VERSION .. " loaded. Storage: " .. storageMode)
