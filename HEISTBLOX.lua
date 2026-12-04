--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local env = getgenv and getgenv() or _G
if env.__HEISTBLOX_HUB_CLEANUP then
	pcall(env.__HEISTBLOX_HUB_CLEANUP)
end
local Config = {
	ToggleKey = Enum.KeyCode.RightShift,
	EspEnabled = true,
	AimEnabled = false,
	HeadOnly = false,
	WallCheck = true,
	AimSmoothness = 0.22,
}

local RoleColors: { [string]: Color3 } = {
	Criminal = Color3.fromRGB(255, 65, 65),
	Police = Color3.fromRGB(65, 135, 255),
	Civilian = Color3.fromRGB(245, 248, 255),
}

local State = {
	MenuVisible = true,
	Collapsed = false,
	Highlights = {} :: { [Player]: Highlight },
	Connections = {} :: { RBXScriptConnection },
}

local EXPANDED_SIZE = UDim2.fromOffset(244, 236)
local COLLAPSED_SIZE = UDim2.fromOffset(244, 36)
local function getPlayerRole(plr: Player): string?
	local attrRole = plr:GetAttribute("Role") or plr:GetAttribute("Team")
	if type(attrRole) == "string" and RoleColors[attrRole] then
		return attrRole
	end

	if plr.Team and RoleColors[plr.Team.Name] then
		return plr.Team.Name
	end

	local char = plr.Character
	if char then
		local charAttr = char:GetAttribute("Role")
		if type(charAttr) == "string" and RoleColors[charAttr] then
			return charAttr
		end
		local roleObj = char:FindFirstChild("Role") or plr:FindFirstChild("Role")
		if roleObj and roleObj:IsA("ValueBase") and type(roleObj.Value) == "string" and RoleColors[roleObj.Value] then
			return roleObj.Value
		end
	end

	return nil
end
local function isVisible(origin: Vector3, part: BasePart, char: Model): boolean
	if not Config.WallCheck then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { char }
	if localPlayer.Character then
		table.insert(ignore, localPlayer.Character)
	end
	params.FilterDescendantsInstances = ignore
	return Workspace:Raycast(origin, part.Position - origin, params) == nil
end
local function getUiParent(): Instance
	if gethui then
		local ok, hui = pcall(gethui)
		if ok and hui then
			return hui
		end
	end
	return localPlayer:FindFirstChildOfClass("PlayerGui") or localPlayer:WaitForChild("PlayerGui")
end

local function enableDrag(handle: GuiObject, target: Frame)
	local dragging = false
	local dragInput: InputObject? = nil
	local startInputPos = Vector2.zero
	local startFramePos = UDim2.new()

	table.insert(State.Connections, handle.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType.Touch then
			dragging = true
			dragInput = input
			startInputPos = Vector2.new(input.Position.X, input.Position.Y)
			startFramePos = target.Position
		end
	end))

	table.insert(State.Connections, handle.InputEnded:Connect(function(input: InputObject)
		if input == dragInput then
			dragging = false
			dragInput = nil
		end
	end))

	table.insert(State.Connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragging and input == dragInput then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - startInputPos
			target.Position = UDim2.new(
				startFramePos.X.Scale,
				startFramePos.X.Offset + delta.X,
				startFramePos.Y.Scale,
				startFramePos.Y.Offset + delta.Y
			)
		end
	end))
end
local function createHeader(main: Frame): (Frame, TextButton)
	local titleBox = Instance.new("Frame")
	titleBox.Name = "TitleBar"
	titleBox.Size = UDim2.new(1, 0, 0, 36)
	titleBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	titleBox.BorderSizePixel = 0
	titleBox.Parent = main

	local titleCorner = Instance.new("UICorner")
	titleCorner.CornerRadius = UDim.new(0, 8)
	titleCorner.Parent = titleBox

	local titleGrad = Instance.new("UIGradient")
	titleGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 45, 55)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 110, 245)),
	})
	titleGrad.Parent = titleBox

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -42, 1, 0)
	titleLabel.Position = UDim2.fromOffset(10, 0)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "HEISTBLOX HUB"
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 14
	titleLabel.Parent = titleBox

	local collapseBtn = Instance.new("TextButton")
	collapseBtn.Name = "CollapseButton"
	collapseBtn.Size = UDim2.fromOffset(26, 26)
	collapseBtn.Position = UDim2.new(1, -31, 0.5, -13)
	collapseBtn.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
	collapseBtn.BackgroundTransparency = 0.25
	collapseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	collapseBtn.Font = Enum.Font.GothamBold
	collapseBtn.TextSize = 15
	collapseBtn.Text = "-"
	collapseBtn.BorderSizePixel = 0
	collapseBtn.Parent = titleBox

	local collapseCorner = Instance.new("UICorner")
	collapseCorner.CornerRadius = UDim.new(0, 6)
	collapseCorner.Parent = collapseBtn

	return titleBox, collapseBtn
end
local function buildHub(): (ScreenGui, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = "HeistbloxHubGui"
	gui.ResetOnSpawn = false

	local main = Instance.new("Frame")
	main.Name = "MainFrame"
	main.Position = UDim2.fromOffset(24, 120)
	main.Size = EXPANDED_SIZE
	main.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	main.BackgroundTransparency = 0.1
	main.BorderSizePixel = 0
	main.ClipsDescendants = true
	main.Visible = State.MenuVisible
	main.Parent = gui

	Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.2
	stroke.Color = Color3.fromRGB(60, 70, 95)
	stroke.Parent = main

	local titleBox, collapseBtn = createHeader(main)
	enableDrag(titleBox, main)

	local container = Instance.new("Frame")
	container.Name = "Content"
	container.Position = UDim2.fromOffset(10, 44)
	container.Size = UDim2.new(1, -20, 1, -54)
	container.BackgroundTransparency = 1
	container.Parent = main

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 7)
	list.Parent = container

	collapseBtn.MouseButton1Click:Connect(function()
		State.Collapsed = not State.Collapsed
		container.Visible = not State.Collapsed
		collapseBtn.Text = if State.Collapsed then "+" else "-"
		main.Size = if State.Collapsed then COLLAPSED_SIZE else EXPANDED_SIZE
	end)

	local function createToggle(label: string, initial: boolean, onChange: (boolean) -> ())
		local active = initial
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, 0, 0, 32)
		btn.BackgroundColor3 = if active then Color3.fromRGB(36, 88, 66) else Color3.fromRGB(36, 40, 50)
		btn.TextColor3 = Color3.fromRGB(242, 245, 250)
		btn.Font = Enum.Font.GothamMedium
		btn.TextSize = 13
		btn.Text = `{label}: {if active then "ON" else "OFF"}`
		btn.BorderSizePixel = 0
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)

		btn.MouseButton1Click:Connect(function()
			active = not active
			btn.BackgroundColor3 = if active then Color3.fromRGB(36, 88, 66) else Color3.fromRGB(36, 40, 50)
			btn.Text = `{label}: {if active then "ON" else "OFF"}`
			onChange(active)
		end)
		btn.Parent = container
	end

	createToggle("Wallhack", Config.EspEnabled, function(v) Config.EspEnabled = v end)
	createToggle("Aimbot", Config.AimEnabled, function(v) Config.AimEnabled = v end)
	createToggle("Head Only", Config.HeadOnly, function(v) Config.HeadOnly = v end)
	createToggle("Wall Check", Config.WallCheck, function(v) Config.WallCheck = v end)

	gui.Parent = getUiParent()
	return gui, main
						end
						local function updateWallhack()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == localPlayer then
			continue
		end

		local hl = State.Highlights[plr]
		if not hl then
			hl = Instance.new("Highlight")
			hl.Name = "HubRoleHighlight"
			hl.FillTransparency = 0.6
			hl.OutlineTransparency = 0.1
			State.Highlights[plr] = hl
		end

		local role = getPlayerRole(plr)
		local color = role and RoleColors[role]
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")

		if Config.EspEnabled and color and char and hum and hum.Health > 0 then
			hl.Adornee = char
			hl.Parent = char
			hl.FillColor = color
			hl.OutlineColor = color
		else
			hl.Parent = nil
		end
	end
						end
						local function getEnemyRole(): string?
	local myRole = getPlayerRole(localPlayer)
	if myRole == "Criminal" then
		return "Police"
	elseif myRole == "Police" then
		return "Criminal"
	end
	return nil
end

local function getAimPart(char: Model): BasePart?
	local head = char:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	if Config.HeadOnly then
		return nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function getClosestEnemyPart(): BasePart?
	if not camera then
		return nil
	end
	local enemyRole = getEnemyRole()
	if not enemyRole then
		return nil
	end

	local myChar = localPlayer.Character
	local myRoot = myChar and (myChar:FindFirstChild("HumanoidRootPart") or myChar:FindFirstChild("Head")) :: BasePart?
	local originPos = if myRoot then myRoot.Position else camera.CFrame.Position

	local closestPart: BasePart? = nil
	local shortestDist = math.huge

	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == localPlayer or getPlayerRole(plr) ~= enemyRole then
			continue
		end
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if char and hum and hum.Health > 0 then
			local targetPart = getAimPart(char)
			if targetPart then
				local dist = (targetPart.Position - originPos).Magnitude
				if dist < shortestDist and isVisible(camera.CFrame.Position, targetPart, char) then
					shortestDist = dist
					closestPart = targetPart
				end
			end
		end
	end

	return closestPart
end

local function updateAimbot(dt: number)
	if not Config.AimEnabled or not camera then
		return
	end
	local targetPart = getClosestEnemyPart()
	if not targetPart then
		return
	end
	local desired = CFrame.lookAt(camera.CFrame.Position, targetPart.Position)
	local alpha = math.clamp(1 - math.exp(-Config.AimSmoothness * 60 * dt), 0, 1)
	camera.CFrame = camera.CFrame:Lerp(desired, alpha)
								end
								local gui, mainFrame = buildHub()

local function cleanup()
	for _, conn in ipairs(State.Connections) do
		conn:Disconnect()
	end
	table.clear(State.Connections)

	for _, hl in pairs(State.Highlights) do
		hl:Destroy()
	end
	table.clear(State.Highlights)

	if gui then
		gui:Destroy()
	end
end

env.__HEISTBLOX_HUB_CLEANUP = cleanup

table.insert(State.Connections, UserInputService.InputBegan:Connect(function(input, gp)
	if not gp and input.KeyCode == Config.ToggleKey then
		State.MenuVisible = not State.MenuVisible
		mainFrame.Visible = State.MenuVisible
	end
end))

table.insert(State.Connections, Players.PlayerRemoving:Connect(function(plr)
	local hl = State.Highlights[plr]
	if hl then
		hl:Destroy()
		State.Highlights[plr] = nil
	end
end))

table.insert(State.Connections, RunService.RenderStepped:Connect(function(dt)
	camera = Workspace.CurrentCamera
	updateWallhack()
	updateAimbot(dt)
end))
								
