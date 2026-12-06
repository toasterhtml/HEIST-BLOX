--!nocheck
--[[
    HEIST HUB  -  HEISTBLOX [FPS]
    Part 1: UI library (Pulse Hub style: sidebar, cards, toggles, sliders, dropdowns)
    Part 2: features built only on public Roblox API (no game-specific names)

    Not run in Roblox from the authoring environment. See the status notes delivered with this file.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local CoreGui = game:GetService("CoreGui")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

--------------------------------------------------------------------------------
-- Config (everything you may want to change lives here)
--------------------------------------------------------------------------------
local Config = {
    Title = "HEIST HUB",
    Subtitle = "HEISTBLOX [FPS]",
    Version = "v1.0",
    DiscordInvite = "",                    -- unset: Discord button is hidden while this is empty
    ToggleKey = Enum.KeyCode.RightShift,
    -- Role keys come from the user. A team matches a role when its name contains the key after both are
    -- normalized: case, spaces, symbols and doubled letters are ignored ("Criminals", "Team Police" and
    -- "Civillian" all match). Add more keys per role if the game uses other words.
    -- Whether HEISTBLOX really stores roles in Player.Team is unverified: use the "Print roles" button in Misc.
    Roles = { Criminal = { "criminal" }, Police = { "police" }, Civilian = { "civilian" } },
}

local Theme = {
    Window = Color3.fromRGB(24, 24, 27),
    Sidebar = Color3.fromRGB(28, 28, 32),
    Card = Color3.fromRGB(40, 40, 45),
    Field = Color3.fromRGB(22, 22, 25),
    Stroke = Color3.fromRGB(72, 72, 80),
    Text = Color3.fromRGB(238, 238, 243),
    SubText = Color3.fromRGB(152, 152, 162),
    Accent = Color3.fromRGB(120, 200, 255),
    Off = Color3.fromRGB(74, 74, 82),
}

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------
local function create(class, props, children)
    local inst = Instance.new(class)
    local parent
    for k, v in pairs(props or {}) do
        if k == "Parent" then
            parent = v
        else
            inst[k] = v
        end
    end
    for _, c in ipairs(children or {}) do
        c.Parent = inst
    end
    inst.Parent = parent
    return inst
end

local function corner(radius, parent)
    return create("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

local function stroke(parent, color, thickness, transparency)
    return create("UIStroke", {
        Color = color or Theme.Stroke,
        Thickness = thickness or 1,
        Transparency = transparency or 0.5,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
end

local function padding(parent, l, t, r, b)
    return create("UIPadding", {
        PaddingLeft = UDim.new(0, l or 0),
        PaddingTop = UDim.new(0, t or 0),
        PaddingRight = UDim.new(0, r or 0),
        PaddingBottom = UDim.new(0, b or 0),
        Parent = parent,
    })
end

local function listLayout(parent, gap, direction)
    return create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        FillDirection = direction or Enum.FillDirection.Vertical,
        Padding = UDim.new(0, gap or 0),
        Parent = parent,
    })
end

local function makeLabel(props)
    local p = {
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamMedium,
        TextSize = 14,
        TextColor3 = Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        Text = "",
    }
    for k, v in pairs(props) do
        p[k] = v
    end
    return create("TextLabel", p)
end

local function tween(inst, duration, props)
    TweenService:Create(inst, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function safe(callback, ...)
    if callback == nil then
        return
    end
    local ok, err = pcall(callback, ...)
    if not ok then
        warn("[HEIST HUB] " .. tostring(err))
    end
end

local function orderer()
    local n = 0
    return function()
        n += 1
        return n
    end
end

local function iconLabel(icon, size, parent, color)
    if type(icon) == "string" and string.find(icon, "rbxassetid://", 1, true) then
        return create("ImageLabel", {
            BackgroundTransparency = 1,
            Image = icon,
            ImageColor3 = color,
            Size = size,
            Parent = parent,
        })
    end
    return create("TextLabel", {
        BackgroundTransparency = 1,
        Text = icon or "•",
        Font = Enum.Font.GothamMedium,
        TextSize = 16,
        TextColor3 = color,
        Size = size,
        Parent = parent,
    })
end

local function mountGui(gui)
    local mounted = false
    if typeof(gethui) == "function" then
        mounted = pcall(function()
            gui.Parent = gethui()
        end)
    end
    if not mounted or gui.Parent == nil then
        mounted = pcall(function()
            gui.Parent = CoreGui
        end)
    end
    if not mounted or gui.Parent == nil then
        gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end
end

--------------------------------------------------------------------------------
-- Library
--------------------------------------------------------------------------------
local Library = { Flags = {}, Connections = {}, Unloaders = {}, Gui = nil }

function Library:Connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(self.Connections, c)
    return c
end

function Library:Destroy()
    for _, fn in ipairs(self.Unloaders) do
        safe(fn)
    end
    for _, c in ipairs(self.Connections) do
        c:Disconnect()
    end
    table.clear(self.Connections)
    if self.Gui then
        self.Gui:Destroy()
        self.Gui = nil
    end
end

-- Element builder: used for sections and for the gear panels of toggles
local function buildElements(container, ctx)
    local api = {}
    local nextOrder = orderer()

    local function wrap()
        local w = create("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = nextOrder(),
            Parent = container,
        })
        listLayout(w, 4)
        return w
    end

    local function register(frame, name)
        if ctx.Register and name then
            ctx.Register(frame, name)
        end
    end

    function api:AddLabel(text)
        local w = wrap()
        local l = makeLabel({
            Text = text,
            TextColor3 = Theme.SubText,
            TextSize = 13,
            TextWrapped = true,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Parent = w,
        })
        register(w, text)
        return { Set = function(_, t) l.Text = t end }
    end

    function api:AddToggle(opts)
        local w = wrap()
        local value = opts.Default == true
        local hasGear = opts.Settings ~= nil
        local row = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 34),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = 0,
            Parent = w,
        })
        makeLabel({
            Text = opts.Name,
            TextWrapped = true,
            Position = UDim2.fromOffset(2, 0),
            Size = UDim2.new(1, hasGear and -86 or -56, 1, 0),
            Parent = row,
        })
        local pill = create("Frame", {
            Size = UDim2.fromOffset(44, 24),
            Position = UDim2.new(1, -46, 0.5, -12),
            BackgroundColor3 = Theme.Off,
            Parent = row,
        })
        corner(12, pill)
        local knob = create("Frame", {
            Size = UDim2.fromOffset(18, 18),
            Position = UDim2.fromOffset(3, 3),
            BackgroundColor3 = Color3.new(1, 1, 1),
            Parent = pill,
        })
        corner(9, knob)

        local function set(v, silent)
            value = v and true or false
            tween(pill, 0.15, { BackgroundColor3 = value and Theme.Accent or Theme.Off })
            tween(knob, 0.15, { Position = value and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3) })
            if opts.Flag then
                Library.Flags[opts.Flag] = value
            end
            if not silent then
                safe(opts.Callback, value)
            end
        end

        row.Activated:Connect(function()
            set(not value)
        end)

        if hasGear then
            local panel = create("Frame", {
                Visible = false,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = Theme.Field,
                BackgroundTransparency = 0.3,
                LayoutOrder = 1,
                Parent = w,
            })
            corner(10, panel)
            padding(panel, 10, 6, 10, 8)
            listLayout(panel, 4)
            local gear = create("TextButton", {
                Size = UDim2.fromOffset(26, 26),
                Position = UDim2.new(1, -80, 0.5, -13),
                BackgroundTransparency = 1,
                Text = "⚙",
                TextSize = 18,
                Font = Enum.Font.GothamMedium,
                TextColor3 = Theme.SubText,
                AutoButtonColor = false,
                ZIndex = 3,
                Parent = row,
            })
            gear.Activated:Connect(function()
                panel.Visible = not panel.Visible
                tween(gear, 0.2, {
                    Rotation = panel.Visible and 90 or 0,
                    TextColor3 = panel.Visible and Theme.Accent or Theme.SubText,
                })
            end)
            safe(opts.Settings, buildElements(panel, ctx))
        end

        set(value, true)
        register(w, opts.Name)
        return { Set = set, Get = function() return value end }
    end

    function api:AddSlider(opts)
        local min, max, step = opts.Min, opts.Max, opts.Step or 1
        local value = math.clamp(opts.Default or min, min, max)
        local w = wrap()
        local row = create("Frame", {
            Size = UDim2.new(1, 0, 0, 48),
            BackgroundTransparency = 1,
            Parent = w,
        })
        makeLabel({ Text = opts.Name, Size = UDim2.new(1, -70, 0, 24), Position = UDim2.fromOffset(2, 0), Parent = row })
        local valueLabel = makeLabel({
            Size = UDim2.fromOffset(66, 24),
            Position = UDim2.new(1, -66, 0, 0),
            TextXAlignment = Enum.TextXAlignment.Right,
            TextColor3 = Theme.SubText,
            Parent = row,
        })
        local bar = create("Frame", {
            Size = UDim2.new(1, -12, 0, 6),
            Position = UDim2.fromOffset(6, 33),
            BackgroundColor3 = Theme.Off,
            Parent = row,
        })
        corner(3, bar)
        local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Accent, Parent = bar })
        corner(3, fill)
        local knob = create("Frame", {
            Size = UDim2.fromOffset(18, 18),
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            BackgroundColor3 = Color3.new(1, 1, 1),
            Parent = bar,
        })
        corner(9, knob)
        local hit = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 28),
            Position = UDim2.fromOffset(0, 22),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            Parent = row,
        })

        local function render(v)
            local rel = (max > min) and (v - min) / (max - min) or 0
            fill.Size = UDim2.fromScale(rel, 1)
            knob.Position = UDim2.new(rel, 0, 0.5, 0)
            valueLabel.Text = tostring(math.floor(v * 100 + 0.5) / 100) .. (opts.Suffix or "")
        end

        local function set(v, silent)
            v = math.clamp(math.floor((v - min) / step + 0.5) * step + min, min, max)
            v = math.floor(v * 10000 + 0.5) / 10000
            local changed = v ~= value
            value = v
            render(v)
            if opts.Flag then
                Library.Flags[opts.Flag] = v
            end
            if changed and not silent then
                safe(opts.Callback, v)
            end
        end

        local dragging = false
        local function fromX(x)
            local rel = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
            set(min + (max - min) * rel)
        end
        hit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                if ctx.Page then
                    ctx.Page.ScrollingEnabled = false
                end
                fromX(input.Position.X)
            end
        end)
        Library:Connect(UserInputService.InputChanged, function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                fromX(input.Position.X)
            end
        end)
        Library:Connect(UserInputService.InputEnded, function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                dragging = false
                if ctx.Page then
                    ctx.Page.ScrollingEnabled = true
                end
            end
        end)

        set(value, true)
        register(w, opts.Name)
        return { Set = set, Get = function() return value end }
    end

    function api:AddDropdown(opts)
        local w = wrap()
        local options = opts.Options or {}
        local value = opts.Default or options[1]
        local row = create("Frame", {
            Size = UDim2.new(1, 0, 0, 38),
            BackgroundTransparency = 1,
            LayoutOrder = 0,
            Parent = w,
        })
        makeLabel({ Text = opts.Name, TextWrapped = true, Position = UDim2.fromOffset(2, 0), Size = UDim2.new(1, -134, 1, 0), Parent = row })
        local btn = create("TextButton", {
            Size = UDim2.fromOffset(128, 30),
            Position = UDim2.new(1, -128, 0.5, -15),
            BackgroundColor3 = Theme.Field,
            Text = "",
            AutoButtonColor = false,
            Parent = row,
        })
        corner(8, btn)
        stroke(btn, Theme.Stroke, 1, 0.4)
        local valueLabel = makeLabel({
            Size = UDim2.new(1, -30, 1, 0),
            Position = UDim2.fromOffset(10, 0),
            TextSize = 13,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = btn,
        })
        local arrow = makeLabel({
            Text = ">",
            Rotation = 90,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextColor3 = Theme.SubText,
            Size = UDim2.fromOffset(18, 30),
            Position = UDim2.new(1, -22, 0, 0),
            Parent = btn,
        })
        local list = create("Frame", {
            Visible = false,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = Theme.Field,
            BackgroundTransparency = 0.15,
            LayoutOrder = 1,
            Parent = w,
        })
        corner(8, list)
        padding(list, 4, 4, 4, 4)
        listLayout(list, 2)

        local rebuild
        local function set(v, silent)
            value = v
            valueLabel.Text = v ~= nil and tostring(v) or "None"
            if opts.Flag then
                Library.Flags[opts.Flag] = v
            end
            rebuild()
            if not silent then
                safe(opts.Callback, v)
            end
        end
        function rebuild()
            for _, c in ipairs(list:GetChildren()) do
                if c:IsA("TextButton") then
                    c:Destroy()
                end
            end
            for i, opt in ipairs(options) do
                local b = create("TextButton", {
                    Size = UDim2.new(1, 0, 0, 28),
                    BackgroundTransparency = 1,
                    Text = tostring(opt),
                    Font = Enum.Font.GothamMedium,
                    TextSize = 13,
                    TextColor3 = (opt == value) and Theme.Accent or Theme.Text,
                    AutoButtonColor = false,
                    LayoutOrder = i,
                    Parent = list,
                })
                b.Activated:Connect(function()
                    list.Visible = false
                    tween(arrow, 0.15, { Rotation = 90 })
                    set(opt)
                end)
            end
        end
        btn.Activated:Connect(function()
            list.Visible = not list.Visible
            tween(arrow, 0.15, { Rotation = list.Visible and 270 or 90 })
        end)

        set(value, true)
        register(w, opts.Name)
        return {
            Set = set,
            Get = function() return value end,
            SetOptions = function(_, newOptions)
                options = newOptions
                if table.find(options, value) == nil then
                    set(options[1], true)
                else
                    rebuild()
                end
            end,
        }
    end

    function api:AddButton(opts)
        local w = wrap()
        local row = create("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, Parent = w })
        if opts.Name then
            makeLabel({ Text = opts.Name, TextWrapped = true, Position = UDim2.fromOffset(2, 0), Size = UDim2.new(1, -100, 1, 0), Parent = row })
        end
        local btn = create("TextButton", {
            Size = opts.Name and UDim2.fromOffset(92, 30) or UDim2.new(1, 0, 0, 30),
            Position = opts.Name and UDim2.new(1, -92, 0.5, -15) or UDim2.fromOffset(0, 4),
            BackgroundColor3 = Theme.Field,
            Text = opts.ButtonText or "Run",
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = Theme.Text,
            AutoButtonColor = false,
            Parent = row,
        })
        corner(8, btn)
        stroke(btn, Theme.Stroke, 1, 0.4)
        btn.MouseEnter:Connect(function() tween(btn, 0.12, { BackgroundColor3 = Theme.Card }) end)
        btn.MouseLeave:Connect(function() tween(btn, 0.12, { BackgroundColor3 = Theme.Field }) end)
        btn.Activated:Connect(function()
            safe(opts.Callback)
        end)
        register(w, opts.Name or opts.ButtonText or "Button")
        return btn
    end

    return api
end

function Library:CreateWindow(opts)
    local camera = Workspace.CurrentCamera
    local vp = camera and camera.ViewportSize or Vector2.new(1280, 720)
    local width = math.min(900, vp.X - 24)
    local height = math.min(520, vp.Y - 24)
    local minW, minH = math.min(520, width), math.min(340, height)
    local SIDE_OPEN, SIDE_CLOSED = 210, 64

    local Window = { Tabs = {} }

    local gui = create("ScreenGui", {
        Name = "HeistHub",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    mountGui(gui)
    Library.Gui = gui

    ---------------------------------------------------------------- window
    local window = create("Frame", {
        Name = "Window",
        Size = UDim2.fromOffset(width, height),
        Position = UDim2.fromOffset((vp.X - width) / 2, (vp.Y - height) / 2),
        BackgroundColor3 = Theme.Window,
        BackgroundTransparency = 0.04,
        ClipsDescendants = true,
        Parent = gui,
    })
    corner(14, window)
    stroke(window, Theme.Stroke, 1.5, 0.35)
    local uiScale = create("UIScale", { Scale = 1, Parent = window })

    ---------------------------------------------------------------- sidebar
    local sidebar = create("Frame", {
        Name = "Sidebar",
        Size = UDim2.new(0, SIDE_OPEN, 1, 0),
        BackgroundColor3 = Theme.Sidebar,
        Parent = window,
    })
    corner(14, sidebar)
    create("Frame", {
        Size = UDim2.new(0, 14, 1, 0),
        Position = UDim2.new(1, -14, 0, 0),
        BackgroundColor3 = Theme.Sidebar,
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    create("Frame", {
        Size = UDim2.new(0, 1, 1, 0),
        Position = UDim2.new(1, -1, 0, 0),
        BackgroundColor3 = Theme.Stroke,
        BackgroundTransparency = 0.5,
        BorderSizePixel = 0,
        Parent = sidebar,
    })

    local logo = create("Frame", {
        Size = UDim2.fromOffset(38, 38),
        Position = UDim2.fromOffset(12, 13),
        BackgroundColor3 = Theme.Accent,
        Parent = sidebar,
    })
    corner(10, logo)
    create("UIGradient", {
        Color = ColorSequence.new(Color3.fromRGB(140, 215, 255), Color3.fromRGB(70, 120, 235)),
        Rotation = 45,
        Parent = logo,
    })
    if opts.Logo then
        create("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = opts.Logo, Parent = logo })
    else
        makeLabel({
            Text = "H",
            Font = Enum.Font.GothamBlack,
            TextSize = 22,
            TextColor3 = Color3.new(1, 1, 1),
            TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.fromScale(1, 1),
            Parent = logo,
        })
    end
    local brandTitle = makeLabel({
        Text = opts.Title,
        Font = Enum.Font.GothamBold,
        TextSize = 17,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(60, 12),
        Size = UDim2.new(1, -108, 0, 22),
        Parent = sidebar,
    })
    local brandSub = makeLabel({
        Text = opts.Subtitle or "",
        TextSize = 12,
        TextColor3 = Theme.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(60, 33),
        Size = UDim2.new(1, -108, 0, 16),
        Parent = sidebar,
    })
    local collapseBtn = create("TextButton", {
        Size = UDim2.fromOffset(30, 30),
        Position = UDim2.new(1, -42, 0, 17),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.3,
        Text = "<",
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = Theme.SubText,
        AutoButtonColor = false,
        ZIndex = 3,
        Parent = sidebar,
    })
    corner(8, collapseBtn)

    local searchBox = create("Frame", {
        Size = UDim2.new(1, -24, 0, 36),
        Position = UDim2.fromOffset(12, 66),
        BackgroundColor3 = Theme.Field,
        Parent = sidebar,
    })
    corner(10, searchBox)
    stroke(searchBox, Theme.Stroke, 1, 0.5)
    makeLabel({
        Text = "🔍",
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromOffset(30, 36),
        Position = UDim2.fromOffset(4, 0),
        Parent = searchBox,
    })
    local searchInput = create("TextBox", {
        Size = UDim2.new(1, -40, 1, 0),
        Position = UDim2.fromOffset(34, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search",
        PlaceholderColor3 = Theme.SubText,
        TextColor3 = Theme.Text,
        Font = Enum.Font.GothamMedium,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        Parent = searchBox,
    })

    local tabList = create("ScrollingFrame", {
        Size = UDim2.new(1, -16, 1, -150),
        Position = UDim2.fromOffset(8, 112),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(),
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Parent = sidebar,
    })
    listLayout(tabList, 4)

    local versionLabel = makeLabel({
        Text = opts.Version or "",
        TextSize = 12,
        TextColor3 = Theme.SubText,
        Position = UDim2.new(0, 16, 1, -28),
        Size = UDim2.new(1, -32, 0, 18),
        Parent = sidebar,
    })

    -- drag zone over the brand area of the sidebar (excludes the collapse button)
    local sideDrag = create("Frame", {
        Size = UDim2.new(1, -52, 0, 64),
        BackgroundTransparency = 1,
        Active = true,
        ZIndex = 2,
        Parent = sidebar,
    })

    ---------------------------------------------------------------- content
    local content = create("Frame", {
        Name = "Content",
        Size = UDim2.new(1, -SIDE_OPEN, 1, 0),
        Position = UDim2.fromOffset(SIDE_OPEN, 0),
        BackgroundTransparency = 1,
        Parent = window,
    })
    local titleLabel = makeLabel({
        Text = "",
        Font = Enum.Font.GothamBold,
        TextSize = 22,
        Position = UDim2.fromOffset(18, 12),
        Size = UDim2.new(1, -150, 0, 28),
        Parent = content,
    })
    local subLabel = makeLabel({
        Text = "",
        TextSize = 13,
        TextColor3 = Theme.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(18, 41),
        Size = UDim2.new(1, -150, 0, 18),
        Parent = content,
    })
    create("Frame", {
        Size = UDim2.new(1, -36, 0, 1),
        Position = UDim2.fromOffset(18, 68),
        BackgroundColor3 = Theme.Stroke,
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
        Parent = content,
    })
    local closeBtn = create("TextButton", {
        Size = UDim2.fromOffset(38, 38),
        Position = UDim2.new(1, -50, 0, 12),
        BackgroundColor3 = Theme.Card,
        BackgroundTransparency = 0.2,
        Text = "X",
        Font = Enum.Font.GothamBold,
        TextSize = 16,
        TextColor3 = Theme.Text,
        AutoButtonColor = false,
        ZIndex = 3,
        Parent = content,
    })
    corner(10, closeBtn)
    if opts.Discord and opts.Discord ~= "" then
        local dc = create("TextButton", {
            Size = UDim2.fromOffset(76, 38),
            Position = UDim2.new(1, -134, 0, 12),
            BackgroundColor3 = Theme.Card,
            BackgroundTransparency = 0.2,
            Text = "Discord",
            Font = Enum.Font.GothamMedium,
            TextSize = 13,
            TextColor3 = Theme.Text,
            AutoButtonColor = false,
            ZIndex = 3,
            Parent = content,
        })
        corner(10, dc)
        dc.Activated:Connect(function()
            if typeof(setclipboard) == "function" then
                pcall(setclipboard, opts.Discord)
                dc.Text = "Copied"
                task.delay(1.5, function()
                    if dc.Parent then
                        dc.Text = "Discord"
                    end
                end)
            end
        end)
    end

    local pages = create("Frame", {
        Size = UDim2.new(1, 0, 1, -76),
        Position = UDim2.fromOffset(0, 76),
        BackgroundTransparency = 1,
        Parent = content,
    })

    local contentDrag = create("Frame", {
        Size = UDim2.new(1, -150, 0, 66),
        BackgroundTransparency = 1,
        Active = true,
        ZIndex = 2,
        Parent = content,
    })

    ---------------------------------------------------------------- resize handle
    local resizeHandle = create("TextButton", {
        Size = UDim2.fromOffset(26, 26),
        Position = UDim2.new(1, -26, 1, -26),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 10,
        Parent = window,
    })
    for i = 0, 2 do
        for j = 0, 2 do
            if i + j <= 2 then
                create("Frame", {
                    Size = UDim2.fromOffset(3, 3),
                    Position = UDim2.fromOffset(19 - i * 6, 19 - j * 6),
                    BackgroundColor3 = Theme.Text,
                    BackgroundTransparency = 0.35,
                    BorderSizePixel = 0,
                    ZIndex = 10,
                    Parent = resizeHandle,
                })
            end
        end
    end

    ---------------------------------------------------------------- drag / resize logic
    local dragging, dragStart, startPos = false, nil, nil
    local function beginDrag(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = window.Position
        end
    end
    sideDrag.InputBegan:Connect(beginDrag)
    contentDrag.InputBegan:Connect(beginDrag)

    local resizing, resizeStart, startSize = false, nil, nil
    resizeHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            resizing = true
            resizeStart = input.Position
            startSize = window.AbsoluteSize
        end
    end)

    Library:Connect(UserInputService.InputChanged, function(input)
        local t = input.UserInputType
        if t ~= Enum.UserInputType.MouseMovement and t ~= Enum.UserInputType.Touch then
            return
        end
        if dragging then
            local d = input.Position - dragStart
            window.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        elseif resizing then
            local d = input.Position - resizeStart
            local cam = Workspace.CurrentCamera
            local view = cam and cam.ViewportSize or Vector2.new(1920, 1080)
            window.Size = UDim2.fromOffset(
                math.clamp(startSize.X + d.X, minW, view.X),
                math.clamp(startSize.Y + d.Y, minH, view.Y)
            )
        end
    end)
    Library:Connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            resizing = false
        end
    end)

    ---------------------------------------------------------------- tabs
    local selectedTab

    local function selectTab(tab)
        selectedTab = tab
        for _, t in ipairs(Window.Tabs) do
            local on = (t == tab)
            t.Page.Visible = on
            tween(t.Button, 0.15, { BackgroundTransparency = on and 0.3 or 1 })
            t.Stroke.Transparency = on and 0.4 or 1
            t.NameLabel.TextColor3 = on and Theme.Text or Theme.SubText
            t.Icon.TextColor3 = on and Theme.Accent or Theme.SubText
        end
        titleLabel.Text = tab.Name
        subLabel.Text = tab.Subtitle
    end

    function Window:AddTab(t)
        local tab = { Name = t.Name, Subtitle = t.Subtitle or "", Sections = {}, Counts = { 0, 0 } }

        tab.Button = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundColor3 = Theme.Card,
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = #Window.Tabs + 1,
            Parent = tabList,
        })
        corner(10, tab.Button)
        tab.Stroke = stroke(tab.Button, Theme.Accent, 1, 1)
        tab.Icon = iconLabel(t.Icon, UDim2.fromOffset(28, 40), tab.Button, Theme.SubText)
        tab.Icon.Position = UDim2.fromOffset(8, 0)
        tab.NameLabel = makeLabel({
            Text = t.Name,
            TextColor3 = Theme.SubText,
            Position = UDim2.fromOffset(44, 0),
            Size = UDim2.new(1, -50, 1, 0),
            Parent = tab.Button,
        })

        tab.Page = create("ScrollingFrame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = Theme.Stroke,
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            CanvasSize = UDim2.new(),
            ScrollingDirection = Enum.ScrollingDirection.Y,
            Visible = false,
            Parent = pages,
        })
        padding(tab.Page, 16, 4, 16, 16)
        local cols = create("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            Parent = tab.Page,
        })
        local colLayout = listLayout(cols, 12, Enum.FillDirection.Horizontal)
        colLayout.VerticalAlignment = Enum.VerticalAlignment.Top
        tab.Columns = {}
        for i = 1, 2 do
            local col = create("Frame", {
                Size = UDim2.new(0.5, -6, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                LayoutOrder = i,
                Parent = cols,
            })
            listLayout(col, 12)
            tab.Columns[i] = col
        end

        tab.Button.Activated:Connect(function()
            selectTab(tab)
        end)

        function tab:AddSection(s)
            local colIndex = s.Column or ((self.Counts[1] <= self.Counts[2]) and 1 or 2)
            self.Counts[colIndex] += 1
            local sec = { Name = s.Name, Elements = {} }

            local card = create("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundColor3 = Theme.Card,
                BackgroundTransparency = 0.25,
                LayoutOrder = self.Counts[colIndex],
                Parent = self.Columns[colIndex],
            })
            corner(12, card)
            stroke(card, Theme.Stroke, 1.5, 0.35)
            listLayout(card, 0)
            sec.Frame = card

            local header = create("TextButton", {
                Size = UDim2.new(1, 0, 0, 46),
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = 0,
                Parent = card,
            })
            local iconBox = create("Frame", {
                Size = UDim2.fromOffset(28, 28),
                Position = UDim2.fromOffset(10, 9),
                BackgroundColor3 = Theme.Field,
                Parent = header,
            })
            corner(8, iconBox)
            local secIcon = iconLabel(s.Icon, UDim2.fromScale(1, 1), iconBox, Theme.Text)
            secIcon.TextSize = 15
            makeLabel({
                Text = s.Name,
                Font = Enum.Font.GothamBold,
                TextSize = 15,
                Position = UDim2.fromOffset(46, 0),
                Size = UDim2.new(1, -80, 1, 0),
                Parent = header,
            })
            local chevron = makeLabel({
                Text = ">",
                Rotation = 90,
                TextColor3 = Theme.SubText,
                TextXAlignment = Enum.TextXAlignment.Center,
                Size = UDim2.fromOffset(24, 46),
                Position = UDim2.new(1, -32, 0, 0),
                Parent = header,
            })

            local body = create("Frame", {
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                BackgroundTransparency = 1,
                LayoutOrder = 1,
                Parent = card,
            })
            padding(body, 12, 0, 12, 10)
            listLayout(body, 6)
            header.Activated:Connect(function()
                body.Visible = not body.Visible
                tween(chevron, 0.15, { Rotation = body.Visible and 90 or 0 })
            end)

            table.insert(self.Sections, sec)
            return buildElements(body, {
                Page = self.Page,
                Register = function(frame, name)
                    table.insert(sec.Elements, { Frame = frame, Name = name })
                end,
            })
        end

        table.insert(Window.Tabs, tab)
        if selectedTab == nil then
            selectTab(tab)
        end
        return tab
    end

    ---------------------------------------------------------------- search
    local function matches(text, q)
        return q == "" or string.find(string.lower(text), q, 1, true) ~= nil
    end
    local function applySearch()
        local q = string.lower(searchInput.Text)
        for _, tab in ipairs(Window.Tabs) do
            local tabMatch = matches(tab.Name, q)
            local tabAny = tabMatch
            for _, sec in ipairs(tab.Sections) do
                local secMatch = tabMatch or matches(sec.Name, q)
                local secAny = secMatch
                for _, el in ipairs(sec.Elements) do
                    local vis = secMatch or matches(el.Name, q)
                    el.Frame.Visible = vis
                    secAny = secAny or vis
                end
                sec.Frame.Visible = secAny
                tabAny = tabAny or secAny
            end
            tab.Button.Visible = tabAny
        end
    end
    searchInput:GetPropertyChangedSignal("Text"):Connect(applySearch)

    ---------------------------------------------------------------- collapse sidebar
    local collapsed = false
    local function setCollapsed(c)
        collapsed = c
        local w = c and SIDE_CLOSED or SIDE_OPEN
        tween(sidebar, 0.2, { Size = UDim2.new(0, w, 1, 0) })
        tween(content, 0.2, { Position = UDim2.fromOffset(w, 0), Size = UDim2.new(1, -w, 1, 0) })
        logo.Visible = not c
        brandTitle.Visible = not c
        brandSub.Visible = not c
        searchBox.Visible = not c
        versionLabel.Visible = not c
        collapseBtn.Text = c and ">" or "<"
        collapseBtn.Position = c and UDim2.new(0.5, -15, 0, 17) or UDim2.new(1, -42, 0, 17)
        for _, t in ipairs(Window.Tabs) do
            t.NameLabel.Visible = not c
        end
    end
    collapseBtn.Activated:Connect(function()
        setCollapsed(not collapsed)
    end)

    ---------------------------------------------------------------- open / close, status pill
    local openBtn = create("TextButton", {
        Size = UDim2.fromOffset(46, 46),
        Position = UDim2.new(0, 12, 0.5, -23),
        BackgroundColor3 = Theme.Accent,
        Text = "H",
        Font = Enum.Font.GothamBlack,
        TextSize = 22,
        TextColor3 = Color3.new(1, 1, 1),
        AutoButtonColor = false,
        Visible = false,
        Parent = gui,
    })
    corner(14, openBtn)
    stroke(openBtn, Color3.new(1, 1, 1), 1.5, 0.6)

    function Window:SetVisible(v)
        if v then
            uiScale.Scale = 0.94
            window.Visible = true
            tween(uiScale, 0.15, { Scale = 1 })
        else
            window.Visible = false
        end
        openBtn.Visible = not v
    end
    function Window:Toggle()
        self:SetVisible(not window.Visible)
    end
    closeBtn.Activated:Connect(function()
        Window:SetVisible(false)
    end)
    openBtn.Activated:Connect(function()
        Window:SetVisible(true)
    end)
    Library:Connect(UserInputService.InputBegan, function(input, processed)
        if not processed and input.KeyCode == Config.ToggleKey then
            Window:Toggle()
        end
    end)

    local statusPill = create("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 8),
        Size = UDim2.fromOffset(0, 32),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Theme.Window,
        BackgroundTransparency = 0.1,
        Parent = gui,
    })
    corner(16, statusPill)
    stroke(statusPill, Theme.Stroke, 1, 0.4)
    padding(statusPill, 14, 0, 14, 0)
    local pillLayout = listLayout(statusPill, 8, Enum.FillDirection.Horizontal)
    pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
    local function pillText(order, text)
        return makeLabel({
            Text = text,
            RichText = true,
            Font = Enum.Font.GothamBold,
            TextSize = 13,
            Size = UDim2.new(0, 0, 1, 0),
            AutomaticSize = Enum.AutomaticSize.X,
            LayoutOrder = order,
            Parent = statusPill,
        })
    end
    local function pillSep(order)
        return create("Frame", {
            Size = UDim2.fromOffset(1, 14),
            BackgroundColor3 = Theme.Stroke,
            BorderSizePixel = 0,
            LayoutOrder = order,
            Parent = statusPill,
        })
    end
    pillText(1, opts.Title)
    pillSep(2)
    local fpsText = pillText(3, "-- FPS")
    pillSep(4)
    local pingText = pillText(5, "-- MS")

    local frames, acc = 0, 0
    Library:Connect(RunService.Heartbeat, function(dt)
        frames += 1
        acc += dt
        if acc >= 0.5 then
            local fps = math.floor(frames / acc + 0.5)
            frames, acc = 0, 0
            local ping = 0
            pcall(function()
                ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5)
            end)
            fpsText.Text = string.format('<font color="#78C8FF">%d</font> <font color="#98989F">FPS</font>', fps)
            pingText.Text = string.format('<font color="#78C8FF">%d</font> <font color="#98989F">MS</font>', ping)
        end
    end)

    function Window:Destroy()
        Library:Destroy()
    end

    return Window
end

--------------------------------------------------------------------------------
-- Part 2: window, tabs and features
--------------------------------------------------------------------------------
local Window = Library:CreateWindow({
    Title = Config.Title,
    Subtitle = Config.Subtitle,
    Version = Config.Version,
    Discord = Config.DiscordInvite,
})
local Flags = Library.Flags

local function cam()
    return Workspace.CurrentCamera
end
local function getHumanoid(char)
    return char and char:FindFirstChildOfClass("Humanoid")
end
local function getRoot(char)
    return char and char:FindFirstChild("HumanoidRootPart")
end
local function isAlive(char)
    local h = getHumanoid(char)
    return h ~= nil and h.Health > 0
end
-- Single place that decides a player's role. Returns "Criminal", "Police", "Civilian" or nil when unknown.
local function normalizeName(s)
    s = string.lower(s):gsub("[^%a]", "")
    return (s:gsub("(%a)%1+", "%1"))
end

local roleByTeamName = {}
local function getRole(p)
    local team = p.Team
    if team == nil then
        return nil
    end
    local name = team.Name
    local cached = roleByTeamName[name]
    if cached ~= nil then
        return cached or nil
    end
    local normalized = normalizeName(name)
    local found = false
    for role, keys in pairs(Config.Roles) do
        for _, key in ipairs(keys) do
            local nk = normalizeName(key)
            if nk ~= "" and string.find(normalized, nk, 1, true) then
                found = role
                break
            end
        end
        if found then
            break
        end
    end
    roleByTeamName[name] = found
    return found or nil
end

local RoleColors = {
    Police = Color3.fromRGB(40, 120, 255),
    Criminal = Color3.fromRGB(255, 50, 50),
    Civilian = Color3.fromRGB(255, 255, 255),
}
local UnknownRoleColor = Color3.fromRGB(150, 150, 150)

-- prefix is "Aim" or "Esp".
-- When any role filter is on, a player whose role (or my own role) could not be resolved is skipped,
-- so a wrong team name in Config.Roles shows up as "no targets" instead of silently targeting everyone.
local function isEnemy(p, prefix)
    if p == LocalPlayer then
        return false
    end
    local ignoreTeam = Flags[prefix .. "IgnoreTeam"]
    local ignoreCivilians = Flags[prefix .. "IgnoreCivilians"]
    if not ignoreTeam and not ignoreCivilians then
        return true
    end
    local role = getRole(p)
    if role == nil then
        return false
    end
    if ignoreTeam then
        local myRole = getRole(LocalPlayer)
        if myRole == nil or role == myRole then
            return false
        end
    end
    if ignoreCivilians and role == "Civilian" then
        return false
    end
    return true
end

local roleLabels = {}
local aimDiagLabel, espDiagLabel
local Diag = { reason = "", players = 0, roleOk = 0, alive = 0, onScreen = 0, inFov = 0, visible = 0 }
local espStats = { players = 0, roleOk = 0, shown = 0 }
local function roleStatusText()
    local role = getRole(LocalPlayer)
    if role then
        return "Your role: " .. role
    end
    local teamName = LocalPlayer.Team and LocalPlayer.Team.Name or "nil"
    return "Your role: UNKNOWN (team = " .. teamName .. "). Check Config.Roles."
end
local function playerNames()
    local t = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            table.insert(t, p.Name)
        end
    end
    table.sort(t)
    return t
end

---------------------------------------------------------------- tabs / UI
local aimTab = Window:AddTab({ Name = "Aimbot", Icon = "🎯", Subtitle = "Camera aim assist with FOV limit, smoothing and prediction" })
local visTab = Window:AddTab({ Name = "Visuals", Icon = "👁", Subtitle = "Highlight ESP, names and health" })
local plrTab = Window:AddTab({ Name = "Player", Icon = "🏃", Subtitle = "Movement and camera" })
local tpTab = Window:AddTab({ Name = "Teleport", Icon = "📍", Subtitle = "Teleport to players" })
local miscTab = Window:AddTab({ Name = "Misc", Icon = "⚙", Subtitle = "Interface and unload" })

-- Aimbot
do
    local s = aimTab:AddSection({ Name = "Aimbot", Icon = "🎯", Column = 1 })
    s:AddToggle({
        Name = "Aimbot", Flag = "Aimbot", Default = false,
        Settings = function(sub)
            sub:AddDropdown({ Name = "Activation", Flag = "AimActivation", Options = { "Hold Right Mouse", "Always On" }, Default = "Always On" })
            sub:AddDropdown({ Name = "Aim Part", Flag = "AimPart", Options = { "Head", "HumanoidRootPart", "UpperTorso", "Torso" }, Default = "Head" })
        end,
    })
    table.insert(roleLabels, s:AddLabel(roleStatusText()))
    aimDiagLabel = s:AddLabel("Aim status: -")
    s:AddToggle({ Name = "Ignore My Team", Flag = "AimIgnoreTeam", Default = true })
    s:AddToggle({ Name = "Ignore Civilians", Flag = "AimIgnoreCivilians", Default = true })
    s:AddToggle({ Name = "Wall Check", Flag = "WallCheck", Default = true })
    s:AddToggle({ Name = "Show FOV Circle", Flag = "ShowFov", Default = true })

    local t = aimTab:AddSection({ Name = "Tuning", Icon = "🎚", Column = 2 })
    t:AddSlider({ Name = "FOV (pixels)", Flag = "AimFov", Min = 20, Max = 600, Step = 5, Default = 150 })
    t:AddSlider({ Name = "Smoothing (1 = instant)", Flag = "AimSmoothing", Min = 1, Max = 30, Step = 1, Default = 6 })
    t:AddSlider({ Name = "Prediction (ms)", Flag = "Prediction", Min = 0, Max = 300, Step = 5, Default = 0, Suffix = " ms" })
end

-- Visuals
do
    local s = visTab:AddSection({ Name = "ESP", Icon = "👁", Column = 1 })
    s:AddToggle({ Name = "ESP Highlight", Flag = "Esp", Default = false })
    s:AddToggle({ Name = "Names + Distance", Flag = "EspNames", Default = true })
    s:AddToggle({ Name = "Health", Flag = "EspHealth", Default = true })
    table.insert(roleLabels, s:AddLabel(roleStatusText()))
    espDiagLabel = s:AddLabel("ESP status: -")
    s:AddToggle({ Name = "Ignore My Team", Flag = "EspIgnoreTeam", Default = true })
    s:AddToggle({ Name = "Ignore Civilians", Flag = "EspIgnoreCivilians", Default = true })

    local a = visTab:AddSection({ Name = "Appearance", Icon = "🎨", Column = 2 })
    a:AddSlider({ Name = "Max Distance", Flag = "EspDistance", Min = 50, Max = 3000, Step = 50, Default = 1000, Suffix = " st" })
    a:AddSlider({ Name = "Fill Transparency", Flag = "EspFill", Min = 0, Max = 1, Step = 0.05, Default = 0.5 })
    a:AddLabel("Roblox renders at most 31 Highlights at once.")
end

-- Player
do
    local m = plrTab:AddSection({ Name = "Movement", Icon = "🏃", Column = 1 })
    m:AddToggle({ Name = "Walk Speed", Flag = "SpeedOn", Default = false })
    m:AddSlider({ Name = "Speed", Flag = "Speed", Min = 16, Max = 200, Step = 1, Default = 32 })
    m:AddToggle({ Name = "Jump Power", Flag = "JumpOn", Default = false })
    m:AddSlider({ Name = "Power", Flag = "Jump", Min = 50, Max = 300, Step = 5, Default = 80 })
    m:AddToggle({ Name = "Infinite Jump", Flag = "InfJump", Default = false })

    local c = plrTab:AddSection({ Name = "Camera", Icon = "📷", Column = 2 })
    c:AddToggle({ Name = "Field of View", Flag = "FovOn", Default = false })
    c:AddSlider({ Name = "FOV", Flag = "Fov", Min = 40, Max = 120, Step = 1, Default = 90 })
end

-- Teleport
local tpDropdown
do
    local s = tpTab:AddSection({ Name = "Players", Icon = "📍", Column = 1 })
    tpDropdown = s:AddDropdown({ Name = "Target", Flag = "TpTarget", Options = playerNames() })
    s:AddButton({
        Name = "Teleport to target", ButtonText = "Teleport",
        Callback = function()
            local target = Players:FindFirstChild(Flags.TpTarget or "")
            local targetRoot = target and getRoot(target.Character)
            local myChar = LocalPlayer.Character
            if targetRoot and myChar and isAlive(myChar) then
                myChar:PivotTo(targetRoot.CFrame * CFrame.new(0, 0, 3))
            end
        end,
    })
    s:AddButton({
        Name = "Refresh list", ButtonText = "Refresh",
        Callback = function()
            tpDropdown:SetOptions(playerNames())
        end,
    })
    Library:Connect(Players.PlayerAdded, function() tpDropdown:SetOptions(playerNames()) end)
    Library:Connect(Players.PlayerRemoving, function() task.defer(function() tpDropdown:SetOptions(playerNames()) end) end)
end

-- Misc
do
    local s = miscTab:AddSection({ Name = "Interface", Icon = "⚙", Column = 1 })
    s:AddLabel("Toggle menu: " .. Config.ToggleKey.Name .. " (or the H button when the menu is closed).")
    s:AddButton({
        Name = "Print roles (debug)", ButtonText = "Print",
        Callback = function()
            for _, p in ipairs(Players:GetPlayers()) do
                print(string.format("[HEIST HUB] %s | team=%s | role=%s",
                    p.Name, p.Team and p.Team.Name or "nil", tostring(getRole(p))))
            end
        end,
    })
    s:AddButton({
        Name = "Unload " .. Config.Title, ButtonText = "Unload",
        Callback = function()
            Library:Destroy()
        end,
    })
end

---------------------------------------------------------------- role status
local roleAcc = 0
Library:Connect(RunService.Heartbeat, function(dt)
    roleAcc += dt
    if roleAcc < 0.5 then
        return
    end
    roleAcc = 0
    local text = roleStatusText()
    for _, l in ipairs(roleLabels) do
        l:Set(text)
    end
    if aimDiagLabel then
        aimDiagLabel:Set(Flags.Aimbot and string.format(
            "Aim: %s | players %d, role ok %d, alive %d, on screen %d, in FOV %d, visible %d",
            Diag.reason, Diag.players, Diag.roleOk, Diag.alive, Diag.onScreen, Diag.inFov, Diag.visible
        ) or "Aim: OFF (turn the Aimbot toggle on)")
    end
    if espDiagLabel then
        espDiagLabel:Set(Flags.Esp and string.format(
            "ESP: players %d, role ok %d, drawn %d", espStats.players, espStats.roleOk, espStats.shown
        ) or "ESP: OFF (turn ESP Highlight on)")
    end
end)

---------------------------------------------------------------- ESP
local espFolder = Instance.new("Folder")
espFolder.Name = "HeistHubEsp"
mountGui(espFolder)
local esp = {}

local function removeEsp(p)
    local e = esp[p]
    if e then
        esp[p] = nil
        e.Highlight:Destroy()
        e.Billboard:Destroy()
    end
end
local function createEsp(p)
    local highlight = create("Highlight", {
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
        FillColor = Color3.fromRGB(255, 70, 70),
        OutlineColor = Color3.new(1, 1, 1),
    })
    local billboard = create("BillboardGui", {
        Size = UDim2.fromOffset(170, 40),
        StudsOffset = Vector3.new(0, 3, 0),
        AlwaysOnTop = true,
        ResetOnSpawn = false,
        Parent = espFolder,
    })
    local text = makeLabel({
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBold,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextStrokeTransparency = 0,
        Parent = billboard,
    })
    esp[p] = { Highlight = highlight, Billboard = billboard, Label = text }
    return esp[p]
end

Library:Connect(Players.PlayerRemoving, removeEsp)
Library:Connect(RunService.Heartbeat, function()
    local c = cam()
    espStats.players, espStats.roleOk, espStats.shown = 0, 0, 0
    for _, p in ipairs(Players:GetPlayers()) do
        local char = p.Character
        local root = getRoot(char)
        local passRole = isEnemy(p, "Esp")
        if p ~= LocalPlayer then
            espStats.players += 1
            if passRole then
                espStats.roleOk += 1
            end
        end
        local show = Flags.Esp and char ~= nil and root ~= nil and isAlive(char) and passRole
        local distance = 0
        if show and c then
            distance = (c.CFrame.Position - root.Position).Magnitude
            show = distance <= (Flags.EspDistance or 1000)
        end
        if show then
            espStats.shown += 1
            local e = esp[p] or createEsp(p)
            e.Highlight.Parent = char
            e.Highlight.Adornee = char
            local roleColor = RoleColors[getRole(p)] or UnknownRoleColor
            e.Highlight.FillColor = roleColor
            e.Highlight.OutlineColor = roleColor
            e.Label.TextColor3 = roleColor
            e.Highlight.FillTransparency = Flags.EspFill or 0.5
            e.Highlight.Enabled = true
            e.Billboard.Adornee = char:FindFirstChild("Head") or root
            e.Billboard.Enabled = Flags.EspNames or Flags.EspHealth
            local line = ""
            if Flags.EspNames then
                line = string.format("%s [%dm]", p.DisplayName, math.floor(distance))
            end
            if Flags.EspHealth then
                local h = getHumanoid(char)
                line = line .. (line ~= "" and "\n" or "") .. string.format("%d HP", math.floor(h.Health))
            end
            e.Label.Text = line
        else
            removeEsp(p)
        end
    end
end)

---------------------------------------------------------------- Aimbot
local fovCircle = create("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    BackgroundTransparency = 1,
    Visible = false,
    Parent = Library.Gui,
})
corner(1000, fovCircle)
stroke(fovCircle, Theme.Accent, 1.5, 0.3)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function aimPartOf(char)
    return char:FindFirstChild(Flags.AimPart or "Head") or getRoot(char)
end
local function hasLineOfSight(part, char)
    local c = cam()
    rayParams.FilterDescendantsInstances = { LocalPlayer.Character }
    local origin = c.CFrame.Position
    local hit = Workspace:Raycast(origin, part.Position - origin, rayParams)
    return hit == nil or hit.Instance:IsDescendantOf(char)
end
local function findTarget()
    local c = cam()
    local view = c.ViewportSize
    local center = Vector2.new(view.X / 2, view.Y / 2)
    local bestPart, bestDist = nil, Flags.AimFov or 150
    local fovLimit = bestDist
    Diag.players, Diag.roleOk, Diag.alive, Diag.onScreen, Diag.inFov, Diag.visible = 0, 0, 0, 0, 0, 0
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            Diag.players += 1
            local char = p.Character
            if char and isEnemy(p, "Aim") then
                Diag.roleOk += 1
                if isAlive(char) then
                    Diag.alive += 1
                    local part = aimPartOf(char)
                    if part then
                        local pos, onScreen = c:WorldToViewportPoint(part.Position)
                        if onScreen then
                            Diag.onScreen += 1
                            local d = (Vector2.new(pos.X, pos.Y) - center).Magnitude
                            if d < fovLimit then
                                Diag.inFov += 1
                                if not Flags.WallCheck or hasLineOfSight(part, char) then
                                    Diag.visible += 1
                                    if d < bestDist then
                                        bestPart, bestDist = part, d
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return bestPart
end

local function aimStep()
    local fov = Flags.AimFov or 150
    fovCircle.Visible = (Flags.Aimbot and Flags.ShowFov) == true
    fovCircle.Size = UDim2.fromOffset(fov * 2, fov * 2)
    if not Flags.Aimbot then
        return
    end
    if not UserInputService.WindowFocused then
        Diag.reason = "blocked: window not focused"
        return
    end
    if not isAlive(LocalPlayer.Character) then
        Diag.reason = "blocked: your character is missing or dead"
        return
    end
    if Flags.AimActivation == "Hold Right Mouse" and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
        Diag.reason = "waiting for right mouse (switch Activation to Always On on mobile)"
        return
    end
    local part = findTarget()
    if not part then
        Diag.reason = "no target"
        return
    end
    Diag.reason = "locked on target"
    local root = getRoot(part.Parent)
    local velocity = root and root.AssemblyLinearVelocity or Vector3.zero
    local aimPos = part.Position + velocity * ((Flags.Prediction or 0) / 1000)
    local c = cam()
    local goal = CFrame.lookAt(c.CFrame.Position, aimPos)
    c.CFrame = c.CFrame:Lerp(goal, 1 / math.max(Flags.AimSmoothing or 1, 1))
end
RunService:BindToRenderStep("HeistHubAim", Enum.RenderPriority.Camera.Value + 1, aimStep)
table.insert(Library.Unloaders, function()
    RunService:UnbindFromRenderStep("HeistHubAim")
end)

---------------------------------------------------------------- Player features
local originals = setmetatable({}, { __mode = "k" })
local originalFov

Library:Connect(RunService.Heartbeat, function()
    local hum = getHumanoid(LocalPlayer.Character)
    if not hum then
        return
    end
    local o = originals[hum]
    if not o then
        o = {}
        originals[hum] = o
    end
    if Flags.SpeedOn then
        if o.speed == nil then o.speed = hum.WalkSpeed end
        hum.WalkSpeed = Flags.Speed or 32
    elseif o.speed ~= nil then
        hum.WalkSpeed = o.speed
        o.speed = nil
    end
    if Flags.JumpOn then
        if o.use == nil then o.use, o.jump = hum.UseJumpPower, hum.JumpPower end
        hum.UseJumpPower = true
        hum.JumpPower = Flags.Jump or 80
    elseif o.use ~= nil then
        hum.UseJumpPower, hum.JumpPower = o.use, o.jump
        o.use, o.jump = nil, nil
    end
end)

Library:Connect(UserInputService.JumpRequest, function()
    if Flags.InfJump then
        local hum = getHumanoid(LocalPlayer.Character)
        if hum then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
end)

RunService:BindToRenderStep("HeistHubFov", Enum.RenderPriority.Camera.Value + 2, function()
    local c = cam()
    if not c then
        return
    end
    if Flags.FovOn then
        if originalFov == nil then originalFov = c.FieldOfView end
        c.FieldOfView = Flags.Fov or 90
    elseif originalFov ~= nil then
        c.FieldOfView = originalFov
        originalFov = nil
    end
end)

table.insert(Library.Unloaders, function()
    RunService:UnbindFromRenderStep("HeistHubFov")
    espFolder:Destroy()
    for p in pairs(esp) do
        local e = esp[p]
        if e and e.Highlight then
            e.Highlight:Destroy()
        end
    end
    table.clear(esp)
    local hum = getHumanoid(LocalPlayer.Character)
    local o = hum and originals[hum]
    if o then
        if o.speed ~= nil then hum.WalkSpeed = o.speed end
        if o.use ~= nil then hum.UseJumpPower, hum.JumpPower = o.use, o.jump end
    end
    local c = cam()
    if c and originalFov ~= nil then
        c.FieldOfView = originalFov
    end
end)

print("[HEIST HUB] loaded. Toggle: " .. Config.ToggleKey.Name)
