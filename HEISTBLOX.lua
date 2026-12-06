--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

export type TeamRole = "Criminal" | "Police" | "Civilian" | "None"
export type TabId = "Visuals" | "Combat" | "Tasks" | "Player"

export type EspRecord = {
	highlight: Highlight?,
	topBillboard: BillboardGui?,
	underBillboard: BillboardGui?,
}

export type HubConfig = {
	activeTab: TabId,
	roleEsp: boolean,
	gearUnderPlayer: boolean,
	lootEsp: boolean,
	taskVaultEsp: boolean,
	autoAim: boolean,
	wallCheck: boolean,
	aimSmooth: number,
	autoInteract: boolean,
	interactRange: number,
	speedBoost: boolean,
	walkSpeed: number,
	fullbright: boolean,
	maxEspRange: number,
	collapsed: boolean,
}

local ESP_INTERVAL: number = 1.4
local TEXT_MAX_DIST: number = 38
local MAX_LABELS: number = 14

local localPlayer: Player = Players.LocalPlayer
local camera: Camera? = workspace.CurrentCamera

local WIKI_WEAPONS_AND_GADGETS: { string } = {
	"R-9 MP", "G3LR", "M15-R", "Volkov-M", "Drakov", "Vekt-R",
	"M9", "HK MP7", "MP7", "Deagle", "M4A4",
	"Drone", "Alarm", "Breaching Charge", "Smoke Grenade",
	"Incendiary Grenade", "Barricade", "Tactical Shield", "Medkit",
}

local WIKI_LOOT_NAMES: { string } = {
	"Loose Cash", "Diamond Watch", "Silver Watch", "Golden Watch",
	"Watch", "Cash", "Money", "Gold", "Diamond", "Jewel",
	"Briefcase", "Painting", "Server", "Laptop", "Keycard",
}

local WIKI_TASK_AND_VAULT_NAMES: { string } = {
	"Vault", "Safe", "Brew", "Task", "Computer", "Terminal",
	"Generator", "Switch", "Fuse", "Drill", "Register", "ATM",
}

local cfg: HubConfig = {
	activeTab = "Visuals",
	roleEsp = true,
	gearUnderPlayer = true,
	lootEsp = false,
	taskVaultEsp = false,
	autoAim = false,
	wallCheck = true,
	aimSmooth = 0.25,
	autoInteract = false,
	interactRange = 14,
	speedBoost = false,
	walkSpeed = 24,
	fullbright = false,
	maxEspRange = 250,
	collapsed = false,
}

local env: { [any]: any } = (typeof(getgenv) == "function" and getgenv()) or _G
if typeof(env.__HEISTBLOX_V7_CLEANUP) == "function" then
	pcall(env.__HEISTBLOX_V7_CLEANUP)
end
local function norm(s: string): string
	return string.lower(string.gsub(s, "[%s_%-]", ""))
end

local function parseRoleString(raw: string): TeamRole?
	local s: string = string.lower(raw)
	if string.find(s, "crim", 1, true) or string.find(s, "rob", 1, true) or string.find(s, "hostile", 1, true) then
		return "Criminal"
	end
	if string.find(s, "pol", 1, true) or string.find(s, "cop", 1, true) or string.find(s, "swat", 1, true) or string.find(s, "order", 1, true) then
		return "Police"
	end
	if string.find(s, "civ", 1, true) or string.find(s, "citizen", 1, true) or string.find(s, "hostage", 1, true) then
		return "Civilian"
	end
	return nil
end

local function scanInstanceForRole(inst: Instance?): TeamRole?
	if not inst then return nil end
	for k: string, v: any in pairs(inst:GetAttributes()) do
		local lk: string = string.lower(k)
		if (string.find(lk, "team", 1, true) or string.find(lk, "role", 1, true) or string.find(lk, "class", 1, true) or string.find(lk, "side", 1, true))
			and type(v) == "string"
		then
			local r: TeamRole? = parseRoleString(v)
			if r then return r end
		end
	end
	for _, d: Instance in ipairs(inst:GetDescendants()) do
		if d:IsA("StringValue") then
			local dn: string = string.lower(d.Name)
			if string.find(dn, "team", 1, true) or string.find(dn, "role", 1, true) or string.find(dn, "class", 1, true) then
				local r: TeamRole? = parseRoleString(d.Value)
				if r then return r end
			end
		end
	end
	return nil
end

local function detectRole(plr: Player): TeamRole
	if plr.Team then
		local r: TeamRole? = parseRoleString(plr.Team.Name)
		if r then return r end
	end
	return scanInstanceForRole(plr) or scanInstanceForRole(plr.Character) or "None"
end

local function getRoleColor(role: TeamRole): Color3
	if role == "Criminal" then return Color3.fromRGB(255, 65, 82) end
	if role == "Police" then return Color3.fromRGB(64, 156, 255) end
	if role == "Civilian" then return Color3.fromRGB(250, 214, 72) end
	return Color3.fromRGB(168, 178, 196)
end

local function getGearColor(role: TeamRole): Color3
	if role == "Criminal" then return Color3.fromRGB(255, 145, 155) end
	if role == "Police" then return Color3.fromRGB(140, 208, 255) end
	if role == "Civilian" then return Color3.fromRGB(255, 236, 145) end
	return Color3.fromRGB(208, 216, 230)
end

local function matchFromList(objName: string, list: { string }): string?
	local nObj: string = norm(objName)
	if #nObj < 2 then return nil end
	for _, entry: string in ipairs(list) do
		local nEntry: string = norm(entry)
		if nObj == nEntry or string.find(nObj, nEntry, 1, true) ~= nil then
			return entry
		end
	end
	return nil
end

local function pushUnique(arr: { string }, val: string): ()
	for _, x: string in ipairs(arr) do
		if x == val then return end
	end
	table.insert(arr, val)
end

local function getPlayerGearText(plr: Player): string
	local char: Model? = plr.Character
	local hand: { string } = {}
	local bag: { string } = {}

	if char then
		for _, ch: Instance in ipairs(char:GetChildren()) do
			if ch:IsA("Tool") then
				pushUnique(hand, matchFromList(ch.Name, WIKI_WEAPONS_AND_GADGETS) or ch.Name)
			end
		end
	end

	local bp: Instance? = plr:FindFirstChildOfClass("Backpack")
	if bp then
		for _, it: Instance in ipairs(bp:GetChildren()) do
			if it:IsA("Tool") then
				pushUnique(bag, matchFromList(it.Name, WIKI_WEAPONS_AND_GADGETS) or it.Name)
			end
		end
	end

	local parts: { string } = {}
	table.insert(parts, if #hand > 0 then ("Hand: " .. table.concat(hand, ", ")) else "Hand: None")
	if #bag > 0 then
		table.insert(parts, "Bag: " .. table.concat(bag, ", "))
	end
	return table.concat(parts, " | ")
end

local function getWorldPos(inst: Instance): Vector3?
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	local p: Instance? = inst.Parent
	if p and p:IsA("BasePart") then return p.Position end
	if p and p:IsA("Model") then return p:GetPivot().Position end
	return nil
end

local function getAdornee(inst: Instance): Instance?
	if inst:IsA("Model") or inst:IsA("BasePart") then return inst end
	local p: Instance? = inst.Parent
	if p and (p:IsA("Model") or p:IsA("BasePart")) then return p end
	return nil
	end
	local playerRecords: { [Player]: EspRecord } = {}
local worldRecords: { [Instance]: EspRecord } = {}
local connections: { RBXScriptConnection } = {}
local lastEspTick: number = 0
local lastInteractTick: number = 0

local function getGuiRoot(): Instance
	if typeof(gethui) == "function" then
		local ok: boolean, hui: any = pcall(gethui)
		if ok and typeof(hui) == "Instance" then return hui end
	end
	return localPlayer:WaitForChild("PlayerGui")
end

local espContainer: Folder = Instance.new("Folder")
espContainer.Name = "HeistBlox_V7_Esp"
espContainer.Parent = getGuiRoot()

local function clearRecord(rec: EspRecord): ()
	if rec.highlight then pcall(function() rec.highlight:Destroy() end) end
	if rec.topBillboard then pcall(function() rec.topBillboard:Destroy() end) end
	if rec.underBillboard then pcall(function() rec.underBillboard:Destroy() end) end
end

local function clearAllEsp(): ()
	for k: Player, rec: EspRecord in pairs(playerRecords) do
		clearRecord(rec)
		playerRecords[k] = nil
	end
	for k: Instance, rec: EspRecord in pairs(worldRecords) do
		clearRecord(rec)
		worldRecords[k] = nil
	end
end

local function makeHighlight(adornee: Instance, color: Color3): Highlight
	local hl: Highlight = Instance.new("Highlight")
	hl.Adornee = adornee
	hl.FillColor = color
	hl.OutlineColor = Color3.fromRGB(255, 255, 255)
	hl.FillTransparency = 0.5
	hl.OutlineTransparency = 0.08
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = espContainer
	return hl
end

local function makeBillboard(adornee: Instance, offset: Vector3, size: UDim2, text: string, color: Color3): BillboardGui
	local bb: BillboardGui = Instance.new("BillboardGui")
	bb.Adornee = adornee
	bb.Size = size
	bb.StudsOffset = offset
	bb.MaxDistance = TEXT_MAX_DIST
	bb.AlwaysOnTop = false
	bb.Parent = espContainer

	local lbl: TextLabel = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.TextWrapped = true
	lbl.Parent = bb
	return bb
end

local function refreshEsp(): ()
	camera = workspace.CurrentCamera or camera
	local myChar: Model? = localPlayer.Character
	local myRoot: BasePart? = if myChar then (myChar:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	local myPos: Vector3 = if myRoot then myRoot.Position else (if camera then camera.CFrame.Position else Vector3.zero)

	clearAllEsp()
	local labelCount: number = 0

	if cfg.roleEsp then
		for _, plr: Player in ipairs(Players:GetPlayers()) do
			if plr ~= localPlayer and plr.Character then
				local char: Model = plr.Character
				local hum: Humanoid? = char:FindFirstChildOfClass("Humanoid")
				local root: BasePart? = char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local head: BasePart? = char:FindFirstChild("Head") :: BasePart?
				local anchor: BasePart? = head or root

				if anchor and root and (not hum or hum.Health > 0) then
					local dist: number = math.floor((root.Position - myPos).Magnitude)
					if dist <= cfg.maxEspRange then
						local role: TeamRole = detectRole(plr)
						local rColor: Color3 = getRoleColor(role)
						local gColor: Color3 = getGearColor(role)
						local hl: Highlight = makeHighlight(char, rColor)
						local topBb: BillboardGui? = nil
						local underBb: BillboardGui? = nil

						if dist <= TEXT_MAX_DIST and labelCount < MAX_LABELS then
							labelCount += 1
							topBb = makeBillboard(anchor, Vector3.new(0, 2.5, 0), UDim2.fromOffset(200, 20), "[" .. role .. "] " .. plr.DisplayName .. " (" .. tostring(dist) .. "m)", rColor)
							if cfg.gearUnderPlayer then
								underBb = makeBillboard(root, Vector3.new(0, -2.9, 0), UDim2.fromOffset(230, 22), getPlayerGearText(plr), gColor)
							end
						end
						playerRecords[plr] = { highlight = hl, topBillboard = topBb, underBillboard = underBb }
					end
				end
			end
		end
	end

	if cfg.lootEsp or cfg.taskVaultEsp then
		for _, desc: Instance in ipairs(workspace:GetDescendants()) do
			if labelCount >= MAX_LABELS then break end
			if desc:IsA("Model") or desc:IsA("BasePart") then
				local lootMatch: string? = if cfg.lootEsp then matchFromList(desc.Name, WIKI_LOOT_NAMES) else nil
				local taskMatch: string? = if (not lootMatch and cfg.taskVaultEsp) then matchFromList(desc.Name, WIKI_TASK_AND_VAULT_NAMES) else nil
				local matched: string? = lootMatch or taskMatch

				if matched then
					local pos: Vector3? = getWorldPos(desc)
					local adornee: Instance? = getAdornee(desc)
					if pos and adornee then
						local dist: number = math.floor((pos - myPos).Magnitude)
						if dist <= cfg.maxEspRange then
							local col: Color3 = if lootMatch
								then (if string.find(matched, "Diamond") then Color3.fromRGB(80, 235, 255)
									elseif string.find(matched, "Golden") then Color3.fromRGB(255, 205, 55)
									else Color3.fromRGB(80, 240, 145))
								else Color3.fromRGB(255, 165, 65)

							local hl: Highlight = makeHighlight(adornee, col)
							local bb: BillboardGui? = nil
							if dist <= TEXT_MAX_DIST then
								labelCount += 1
								bb = makeBillboard(adornee, Vector3.new(0, 1.3, 0), UDim2.fromOffset(145, 18), matched .. " [" .. tostring(dist) .. "m]", col)
							end
							worldRecords[desc] = { highlight = hl, topBillboard = bb }
						end
					end
				end
			end
		end
	end
end

local function canTargetRole(myRole: TeamRole, targetPlr: Player, targetRole: TeamRole): boolean
	if targetPlr == localPlayer then return false end
	if myRole == "Civilian" or targetRole == "Civilian" then return false end
	if myRole == "Criminal" then return targetRole == "Police" end
	if myRole == "Police" then return targetRole == "Criminal" end
	return targetRole == "Criminal" or targetRole == "Police"
end

local function isVisible(origin: Vector3, targetPart: BasePart, targetChar: Model): boolean
	if not cfg.wallCheck then return true end
	local params: RaycastParams = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	if localPlayer.Character then table.insert(ignore, localPlayer.Character) end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local res: RaycastResult? = workspace:Raycast(origin, targetPart.Position - origin, params)
	return (res == nil) or res.Instance:IsDescendantOf(targetChar)
end

local function stepAutoAim(): ()
	if not cfg.autoAim then return end
	camera = workspace.CurrentCamera or camera
	local cam: Camera? = camera
	if not cam then return end

	local myRole: TeamRole = detectRole(localPlayer)
	if myRole == "Civilian" then return end

	local camPos: Vector3 = cam.CFrame.Position
	local center: Vector2 = Vector2.new(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * 0.5)
	local bestPart: BasePart? = nil
	local bestScore: number = math.huge

	for _, plr: Player in ipairs(Players:GetPlayers()) do
		if plr.Character and canTargetRole(myRole, plr, detectRole(plr)) then
			local char: Model = plr.Character
			local hum: Humanoid? = char:FindFirstChildOfClass("Humanoid")
			local part: BasePart? = (char:FindFirstChild("Head") :: BasePart?) or (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
			if part and (not hum or hum.Health > 0) then
				local dist: number = (part.Position - camPos).Magnitude
				if dist <= cfg.maxEspRange then
					local sp: Vector3, onScreen: boolean = cam:WorldToViewportPoint(part.Position)
					if onScreen and sp.Z > 0 and isVisible(camPos, part, char) then
						local score: number = (Vector2.new(sp.X, sp.Y) - center).Magnitude + (dist * 0.4)
						if score < bestScore then
							bestScore = score
							bestPart = part
						end
					end
				end
			end
		end
	end

	if bestPart then
		local desired: CFrame = CFrame.lookAt(cam.CFrame.Position, bestPart.Position)
		cam.CFrame = cam.CFrame:Lerp(desired, math.clamp(cfg.aimSmooth, 0.05, 1))
	end
end

local function stepAutoInteract(): ()
	if not cfg.autoInteract then return end
	local now: number = os.clock()
	if now - lastInteractTick < 0.35 then return end
	lastInteractTick = now

	local char: Model? = localPlayer.Character
	local root: BasePart? = if char then (char:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	if not root then return end

	for _, desc: Instance in ipairs(workspace:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Enabled then
			local pos: Vector3? = if desc.Parent then getWorldPos(desc.Parent) else nil
			if pos and (pos - root.Position).Magnitude <= cfg.interactRange then
				pcall(function() fireproximityprompt(desc) end)
			end
		end
	end
end

local function applyPlayerMods(): ()
	local char: Model? = localPlayer.Character
	local hum: Humanoid? = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		hum.WalkSpeed = if cfg.speedBoost then cfg.walkSpeed else 16
	end
	if cfg.fullbright then
		Lighting.Brightness = 2.4
		Lighting.ClockTime = 14
		Lighting.GlobalShadows = false
	end
												end
												local PALETTE = {
	bgMain = Color3.fromRGB(11, 13, 19),
	bgSide = Color3.fromRGB(16, 19, 28),
	bgCard = Color3.fromRGB(19, 23, 34),
	bgRow = Color3.fromRGB(25, 30, 44),
	bgRowHover = Color3.fromRGB(32, 38, 56),
	border = Color3.fromRGB(48, 58, 84),
	accentBlue = Color3.fromRGB(64, 156, 255),
	accentRed = Color3.fromRGB(255, 65, 82),
	textMain = Color3.fromRGB(242, 246, 255),
	textSub = Color3.fromRGB(142, 154, 180),
	pillOff = Color3.fromRGB(46, 54, 74),
}

local screenGui: ScreenGui = Instance.new("ScreenGui")
screenGui.Name = "HeistBlox_V7_ProGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 1000
screenGui.Parent = getGuiRoot()

-- Toast уведомления внизу справа
local toastHolder: Frame = Instance.new("Frame")
toastHolder.Size = UDim2.fromOffset(230, 140)
toastHolder.Position = UDim2.new(1, -244, 1, -154)
toastHolder.BackgroundTransparency = 1
toastHolder.ZIndex = 40
toastHolder.Parent = screenGui

local toastLayout: UIListLayout = Instance.new("UIListLayout")
toastLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
toastLayout.Padding = UDim.new(0, 6)
toastLayout.Parent = toastHolder

local function pushToast(title: string, accent: Color3): ()
	local toast: Frame = Instance.new("Frame")
	toast.Size = UDim2.new(1, 0, 0, 32)
	toast.BackgroundColor3 = PALETTE.bgSide
	toast.BackgroundTransparency = 0.08
	toast.BorderSizePixel = 0
	toast.Parent = toastHolder
	Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 8)

	local st: UIStroke = Instance.new("UIStroke")
	st.Color = accent
	st.Thickness = 1.2
	st.Parent = toast

	local bar: Frame = Instance.new("Frame")
	bar.Size = UDim2.new(0, 3, 1, -10)
	bar.Position = UDim2.fromOffset(6, 5)
	bar.BackgroundColor3 = accent
	bar.BorderSizePixel = 0
	bar.Parent = toast
	Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

	local lbl: TextLabel = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -20, 1, 0)
	lbl.Position = UDim2.fromOffset(15, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = title
	lbl.TextColor3 = PALETTE.textMain
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamSemibold
	lbl.TextSize = 11
	lbl.Parent = toast

	task.delay(1.8, function()
		if toast and toast.Parent then
			local tw: Tween = TweenService:Create(toast, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
			tw:Play()
			tw.Completed:Wait()
			pcall(function() toast:Destroy() end)
		end
	end)
end

-- Главное окно
local mainWin: Frame = Instance.new("Frame")
mainWin.Name = "MainWindow"
mainWin.Size = UDim2.fromOffset(620, 370)
mainWin.Position = UDim2.fromScale(0.15, 0.13)
mainWin.BackgroundColor3 = PALETTE.bgMain
mainWin.BorderSizePixel = 0
mainWin.Active = true
mainWin.Draggable = true
mainWin.Parent = screenGui
Instance.new("UICorner", mainWin).CornerRadius = UDim.new(0, 16)

local winStroke: UIStroke = Instance.new("UIStroke")
winStroke.Color = Color3.fromRGB(255, 255, 255)
winStroke.Thickness = 1.6
winStroke.Parent = mainWin

local winGrad: UIGradient = Instance.new("UIGradient")
winGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, PALETTE.accentRed),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(110, 95, 235)),
	ColorSequenceKeypoint.new(1, PALETTE.accentBlue),
})
winGrad.Rotation = 25
winGrad.Parent = winStroke

-- Сайдбар
local sidePanel: Frame = Instance.new("Frame")
sidePanel.Size = UDim2.new(0, 178, 1, -12)
sidePanel.Position = UDim2.fromOffset(6, 6)
sidePanel.BackgroundColor3 = PALETTE.bgSide
sidePanel.BorderSizePixel = 0
sidePanel.Parent = mainWin
Instance.new("UICorner", sidePanel).CornerRadius = UDim.new(0, 12)

local titleRow: Frame = Instance.new("Frame")
titleRow.Size = UDim2.new(1, -16, 0, 32)
titleRow.Position = UDim2.fromOffset(10, 8)
titleRow.BackgroundTransparency = 1
titleRow.Parent = sidePanel

local badgeIcon: Frame = Instance.new("Frame")
badgeIcon.Size = UDim2.fromOffset(24, 24)
badgeIcon.Position = UDim2.fromOffset(0, 4)
badgeIcon.BackgroundColor3 = PALETTE.accentBlue
badgeIcon.BorderSizePixel = 0
badgeIcon.Parent = titleRow
Instance.new("UICorner", badgeIcon).CornerRadius = UDim.new(0, 7)

local badgeTxt: TextLabel = Instance.new("TextLabel")
badgeTxt.Size = UDim2.fromScale(1, 1)
badgeTxt.BackgroundTransparency = 1
badgeTxt.Text = "HB"
badgeTxt.TextColor3 = Color3.fromRGB(255, 255, 255)
badgeTxt.Font = Enum.Font.GothamBlack
badgeTxt.TextSize = 11
badgeTxt.Parent = badgeIcon

local brandLbl: TextLabel = Instance.new("TextLabel")
brandLbl.Size = UDim2.new(1, -32, 0, 16)
brandLbl.Position = UDim2.fromOffset(32, 2)
brandLbl.BackgroundTransparency = 1
brandLbl.Text = "HEISTBLOX"
brandLbl.TextColor3 = PALETTE.textMain
brandLbl.TextXAlignment = Enum.TextXAlignment.Left
brandLbl.Font = Enum.Font.GothamBlack
brandLbl.TextSize = 13
brandLbl.Parent = titleRow

local verLbl: TextLabel = Instance.new("TextLabel")
verLbl.Size = UDim2.new(1, -32, 0, 12)
verLbl.Position = UDim2.fromOffset(32, 18)
verLbl.BackgroundTransparency = 1
verLbl.Text = "WIKI EDITION • V7"
verLbl.TextColor3 = PALETTE.accentBlue
verLbl.TextXAlignment = Enum.TextXAlignment.Left
verLbl.Font = Enum.Font.GothamBold
verLbl.TextSize = 9
verLbl.Parent = titleRow

local searchBox: TextBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -18, 0, 28)
searchBox.Position = UDim2.fromOffset(9, 46)
searchBox.BackgroundColor3 = PALETTE.bgRow
searchBox.PlaceholderText = "Search features..."
searchBox.PlaceholderColor3 = PALETTE.textSub
searchBox.Text = ""
searchBox.TextColor3 = PALETTE.textMain
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 11
searchBox.ClearTextOnFocus = false
searchBox.Parent = sidePanel
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 8)
Instance.new("UIStroke", searchBox).Color = PALETTE.border

local navHolder: Frame = Instance.new("Frame")
navHolder.Size = UDim2.new(1, -18, 1, -124)
navHolder.Position = UDim2.fromOffset(9, 82)
navHolder.BackgroundTransparency = 1
navHolder.Parent = sidePanel

local navLayout: UIListLayout = Instance.new("UIListLayout")
navLayout.Padding = UDim.new(0, 5)
navLayout.SortOrder = Enum.SortOrder.LayoutOrder
navLayout.Parent = navHolder

-- Нижняя карточка профиля / роли в сайдбаре
local profileCard: Frame = Instance.new("Frame")
profileCard.Size = UDim2.new(1, -18, 0, 34)
profileCard.Position = UDim2.new(0, 9, 1, -42)
profileCard.BackgroundColor3 = PALETTE.bgRow
profileCard.BorderSizePixel = 0
profileCard.Parent = sidePanel
Instance.new("UICorner", profileCard).CornerRadius = UDim.new(0, 8)
Instance.new("UIStroke", profileCard).Color = PALETTE.border

local roleDot: Frame = Instance.new("Frame")
roleDot.Size = UDim2.fromOffset(8, 8)
roleDot.Position = UDim2.fromOffset(10, 13)
roleDot.BackgroundColor3 = PALETTE.accentBlue
roleDot.BorderSizePixel = 0
roleDot.Parent = profileCard
Instance.new("UICorner", roleDot).CornerRadius = UDim.new(1, 0)

local rolePill: TextLabel = Instance.new("TextLabel")
rolePill.Size = UDim2.new(1, -26, 1, 0)
rolePill.Position = UDim2.fromOffset(24, 0)
rolePill.BackgroundTransparency = 1
rolePill.Text = "Role: Detecting..."
rolePill.TextColor3 = PALETTE.textMain
rolePill.TextXAlignment = Enum.TextXAlignment.Left
rolePill.Font = Enum.Font.GothamBold
rolePill.TextSize = 11
rolePill.Parent = profileCard
												local rightArea: Frame = Instance.new("Frame")
rightArea.Size = UDim2.new(1, -196, 1, -12)
rightArea.Position = UDim2.fromOffset(190, 6)
rightArea.BackgroundTransparency = 1
rightArea.Parent = mainWin

local topBar: Frame = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 44)
topBar.BackgroundTransparency = 1
topBar.Parent = rightArea

local headerTitle: TextLabel = Instance.new("TextLabel")
headerTitle.Size = UDim2.new(1, -78, 0, 22)
headerTitle.Position = UDim2.fromOffset(2, 2)
headerTitle.BackgroundTransparency = 1
headerTitle.Text = "Visuals"
headerTitle.TextColor3 = PALETTE.textMain
headerTitle.TextXAlignment = Enum.TextXAlignment.Left
headerTitle.Font = Enum.Font.GothamBold
headerTitle.TextSize = 17
headerTitle.Parent = topBar

local headerSub: TextLabel = Instance.new("TextLabel")
headerSub.Size = UDim2.new(1, -78, 0, 16)
headerSub.Position = UDim2.fromOffset(2, 24)
headerSub.BackgroundTransparency = 1
headerSub.Text = "Role highlights, wiki gear under player & loot markers"
headerSub.TextColor3 = PALETTE.textSub
headerSub.TextXAlignment = Enum.TextXAlignment.Left
headerSub.Font = Enum.Font.Gotham
headerSub.TextSize = 11
headerSub.Parent = topBar

local hpBtn: TextButton = Instance.new("TextButton")
hpBtn.Size = UDim2.fromOffset(34, 28)
hpBtn.Position = UDim2.new(1, -70, 0, 6)
hpBtn.BackgroundColor3 = PALETTE.bgRow
hpBtn.Text = "HP"
hpBtn.TextColor3 = PALETTE.accentBlue
hpBtn.Font = Enum.Font.GothamBlack
hpBtn.TextSize = 11
hpBtn.Parent = topBar
Instance.new("UICorner", hpBtn).CornerRadius = UDim.new(0, 8)
Instance.new("UIStroke", hpBtn).Color = PALETTE.border

local closeBtn: TextButton = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(30, 28)
closeBtn.Position = UDim2.new(1, -30, 0, 6)
closeBtn.BackgroundColor3 = Color3.fromRGB(64, 26, 36)
closeBtn.Text = "X"
closeBtn.TextColor3 = PALETTE.accentRed
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Parent = topBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 8)

local pagesContainer: Frame = Instance.new("Frame")
pagesContainer.Size = UDim2.new(1, 0, 1, -50)
pagesContainer.Position = UDim2.fromOffset(0, 50)
pagesContainer.BackgroundTransparency = 1
pagesContainer.Parent = rightArea

local tabPages: { [TabId]: ScrollingFrame } = {}
for _, id: TabId in ipairs({ "Visuals", "Combat", "Tasks", "Player" }) do
	local page: ScrollingFrame = Instance.new("ScrollingFrame")
	page.Name = "Page_" .. id
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 3
	page.ScrollBarImageColor3 = PALETTE.accentBlue
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.CanvasSize = UDim2.fromScale(0, 0)
	page.Visible = (id == cfg.activeTab)
	page.Parent = pagesContainer

	local gl: UIGridLayout = Instance.new("UIGridLayout")
	gl.CellSize = UDim2.new(0.5, -5, 0, 58)
	gl.CellPadding = UDim2.fromOffset(8, 8)
	gl.SortOrder = Enum.SortOrder.LayoutOrder
	gl.Parent = page
	tabPages[id] = page
end

type SearchNode = { queryKey: string, card: Frame, tab: TabId }
local searchNodes: { SearchNode } = {}

local function createToggleCard(tab: TabId, title: string, desc: string, initState: boolean, order: number, callback: (boolean) -> ()): ()
	local active: boolean = initState
	local card: Frame = Instance.new("Frame")
	card.LayoutOrder = order
	card.BackgroundColor3 = PALETTE.bgCard
	card.BorderSizePixel = 0
	card.Parent = tabPages[tab]
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)

	local st: UIStroke = Instance.new("UIStroke")
	st.Color = if active then PALETTE.accentBlue else PALETTE.border
	st.Thickness = 1.1
	st.Parent = card

	local tLbl: TextLabel = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(1, -62, 0, 18)
	tLbl.Position = UDim2.fromOffset(10, 9)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = title
	tLbl.TextColor3 = PALETTE.textMain
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 12
	tLbl.Parent = card

	local dLbl: TextLabel = Instance.new("TextLabel")
	dLbl.Size = UDim2.new(1, -62, 0, 22)
	dLbl.Position = UDim2.fromOffset(10, 28)
	dLbl.BackgroundTransparency = 1
	dLbl.Text = desc
	dLbl.TextColor3 = PALETTE.textSub
	dLbl.TextXAlignment = Enum.TextXAlignment.Left
	dLbl.TextYAlignment = Enum.TextYAlignment.Top
	dLbl.Font = Enum.Font.Gotham
	dLbl.TextSize = 10
	dLbl.TextWrapped = true
	dLbl.Parent = card

	local pill: TextButton = Instance.new("TextButton")
	pill.Size = UDim2.fromOffset(42, 22)
	pill.Position = UDim2.new(1, -50, 0.5, -11)
	pill.BackgroundColor3 = if active then PALETTE.accentBlue else PALETTE.pillOff
	pill.Text = ""
	pill.AutoButtonColor = false
	pill.Parent = card
	Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

	local knob: Frame = Instance.new("Frame")
	knob.Size = UDim2.fromOffset(16, 16)
	knob.Position = if active then UDim2.fromOffset(23, 3) else UDim2.fromOffset(3, 3)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.Parent = pill
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	pill.MouseButton1Click:Connect(function()
		active = not active
		TweenService:Create(pill, TweenInfo.new(0.18), {
			BackgroundColor3 = if active then PALETTE.accentBlue else PALETTE.pillOff,
		}):Play()
		TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = if active then UDim2.fromOffset(23, 3) else UDim2.fromOffset(3, 3),
		}):Play()
		st.Color = if active then PALETTE.accentBlue else PALETTE.border
		pushToast(title .. (if active then ": ON" else ": OFF"), if active then PALETTE.accentBlue else PALETTE.accentRed)
		callback(active)
	end)

	table.insert(searchNodes, { queryKey = string.lower(title .. " " .. desc), card = card, tab = tab })
end

local function createSliderCard(tab: TabId, title: string, minVal: number, maxVal: number, initVal: number, suffix: string, order: number, onChange: (number) -> ()): ()
	local current: number = initVal
	local card: Frame = Instance.new("Frame")
	card.LayoutOrder = order
	card.BackgroundColor3 = PALETTE.bgCard
	card.BorderSizePixel = 0
	card.Parent = tabPages[tab]
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 10)
	Instance.new("UIStroke", card).Color = PALETTE.border

	local tLbl: TextLabel = Instance.new("TextLabel")
	tLbl.Size = UDim2.new(0.65, 0, 0, 18)
	tLbl.Position = UDim2.fromOffset(10, 8)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = title
	tLbl.TextColor3 = PALETTE.textMain
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextSize = 12
	tLbl.Parent = card

	local vLbl: TextLabel = Instance.new("TextLabel")
	vLbl.Size = UDim2.new(0.35, -10, 0, 18)
	vLbl.Position = UDim2.fromScale(0.65, 0) + UDim2.fromOffset(0, 8)
	vLbl.BackgroundTransparency = 1
	vLbl.Text = tostring(current) .. suffix
	vLbl.TextColor3 = PALETTE.accentBlue
	vLbl.TextXAlignment = Enum.TextXAlignment.Right
	vLbl.Font = Enum.Font.GothamBold
	vLbl.TextSize = 11
	vLbl.Parent = card

	local track: TextButton = Instance.new("TextButton")
	track.Size = UDim2.new(1, -20, 0, 8)
	track.Position = UDim2.fromOffset(10, 36)
	track.BackgroundColor3 = PALETTE.pillOff
	track.Text = ""
	track.AutoButtonColor = false
	track.Parent = card
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local initRatio: number = math.clamp((current - minVal) / (maxVal - minVal), 0, 1)
	local fill: Frame = Instance.new("Frame")
	fill.Size = UDim2.fromScale(initRatio, 1)
	fill.BackgroundColor3 = PALETTE.accentBlue
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	local sliding: boolean = false
	local function updateFromX(absX: number): ()
		local ratio: number = math.clamp((absX - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		local val: number = math.floor(minVal + (maxVal - minVal) * ratio + 0.5)
		current = val
		fill.Size = UDim2.fromScale(ratio, 1)
		vLbl.Text = tostring(val) .. suffix
		onChange(val)
	end

	track.InputBegan:Connect(function(inp: InputObject)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			sliding = true
			updateFromX(inp.Position.X)
		end
	end)

	table.insert(connections, UserInputService.InputChanged:Connect(function(inp: InputObject)
		if sliding and (inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch) then
			updateFromX(inp.Position.X)
		end
	end))

	table.insert(connections, UserInputService.InputEnded:Connect(function(inp: InputObject)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
			sliding = false
		end
	end))

	table.insert(searchNodes, { queryKey = string.lower(title), card = card, tab = tab })
																				end
																				-- Вкладка Visuals
createToggleCard("Visuals", "Role Highlights", "Crimson, Blue & Yellow outlines", cfg.roleEsp, 1, function(v: boolean) cfg.roleEsp = v refreshEsp() end)
createToggleCard("Visuals", "Gear Under Player", "Wiki weapons & gadgets below feet", cfg.gearUnderPlayer, 2, function(v: boolean) cfg.gearUnderPlayer = v refreshEsp() end)
createToggleCard("Visuals", "Wiki Loot ESP", "Cash, Watches, Keycards & Paintings", cfg.lootEsp, 3, function(v: boolean) cfg.lootEsp = v refreshEsp() end)
createSliderCard("Visuals", "ESP Max Distance", 50, 800, cfg.maxEspRange, "m", 4, function(v: number) cfg.maxEspRange = v refreshEsp() end)

-- Вкладка Combat
createToggleCard("Combat", "Safe Auto Aim", "Locks Police for Crim; OFF for Civ", cfg.autoAim, 1, function(v: boolean) cfg.autoAim = v end)
createToggleCard("Combat", "Wall Check", "Raycast visibility before aiming", cfg.wallCheck, 2, function(v: boolean) cfg.wallCheck = v end)
createSliderCard("Combat", "Aim Smoothness", 5, 100, math.floor(cfg.aimSmooth * 100), "%", 3, function(v: number) cfg.aimSmooth = v / 100 end)

-- Вкладка Tasks
createToggleCard("Tasks", "Tasks & Vaults ESP", "Highlights objectives, safes & brews", cfg.taskVaultEsp, 1, function(v: boolean) cfg.taskVaultEsp = v refreshEsp() end)
createToggleCard("Tasks", "Auto Interact", "Triggers nearby tasks & loot prompts", cfg.autoInteract, 2, function(v: boolean) cfg.autoInteract = v end)
createSliderCard("Tasks", "Interact Radius", 6, 25, cfg.interactRange, "m", 3, function(v: number) cfg.interactRange = v end)

-- Вкладка Player
createToggleCard("Player", "Speed Boost", "Custom movement speed multiplier", cfg.speedBoost, 1, function(v: boolean) cfg.speedBoost = v applyPlayerMods() end)
createSliderCard("Player", "WalkSpeed", 16, 40, cfg.walkSpeed, "", 2, function(v: number) cfg.walkSpeed = v applyPlayerMods() end)
createToggleCard("Player", "Fullbright", "Clear vision inside dark vaults", cfg.fullbright, 3, function(v: boolean)
	cfg.fullbright = v
	if not v then Lighting.GlobalShadows = true end
	applyPlayerMods()
end)

-- Навигация по вкладкам
local TAB_DESCRIPTIONS: { [TabId]: string } = {
	Visuals = "Role highlights, wiki gear under player & loot markers",
	Combat = "Role-safe aimbot with line-of-sight raycast check",
	Tasks = "Civilian tasks, vaults & auto ProximityPrompt trigger",
	Player = "Movement speed boost & dark interior fullbright",
}

local navButtons: { [TabId]: TextButton } = {}
local function switchTab(target: TabId): ()
	cfg.activeTab = target
	headerTitle.Text = target
	headerSub.Text = TAB_DESCRIPTIONS[target]
	for id: TabId, page: ScrollingFrame in pairs(tabPages) do
		page.Visible = (id == target)
	end
	for id: TabId, btn: TextButton in pairs(navButtons) do
		local isSel: boolean = (id == target)
		TweenService:Create(btn, TweenInfo.new(0.16), {
			BackgroundColor3 = if isSel then PALETTE.bgRowHover else PALETTE.bgSide,
			TextColor3 = if isSel then PALETTE.accentBlue else PALETTE.textSub,
		}):Play()
	end
end

for idx: number, id: TabId in ipairs({ "Visuals", "Combat", "Tasks", "Player" }) do
	local btn: TextButton = Instance.new("TextButton")
	btn.LayoutOrder = idx
	btn.Size = UDim2.new(1, 0, 0, 32)
	btn.BackgroundColor3 = if id == cfg.activeTab then PALETTE.bgRowHover else PALETTE.bgSide
	btn.Text = "   " .. id
	btn.TextColor3 = if id == cfg.activeTab then PALETTE.accentBlue else PALETTE.textSub
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 12
	btn.AutoButtonColor = false
	btn.Parent = navHolder
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
	navButtons[id] = btn
	btn.MouseButton1Click:Connect(function() switchTab(id) end)
end

-- Поиск
table.insert(connections, searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local q: string = string.lower(searchBox.Text)
	if q == "" then
		for _, node: SearchNode in ipairs(searchNodes) do
			node.card.Parent = tabPages[node.tab]
			node.card.Visible = true
		end
		switchTab(cfg.activeTab)
		return
	end
	headerTitle.Text = "Search Results"
	headerSub.Text = "Showing matching features across all tabs"
	for _, page: ScrollingFrame in pairs(tabPages) do
		page.Visible = (page == tabPages["Visuals"])
	end
	for _, node: SearchNode in ipairs(searchNodes) do
		local match: boolean = string.find(node.queryKey, q, 1, true) ~= nil
		node.card.Parent = tabPages["Visuals"]
		node.card.Visible = match
	end
end))

-- Перетаскиваемый куб HP с анимированным градиентом
local hpCube: TextButton = Instance.new("TextButton")
hpCube.Name = "HP_Cube"
hpCube.Size = UDim2.fromOffset(54, 54)
hpCube.Position = UDim2.fromScale(0.05, 0.22)
hpCube.BackgroundColor3 = Color3.fromRGB(9, 10, 14)
hpCube.BorderSizePixel = 0
hpCube.Text = "HP"
hpCube.TextColor3 = PALETTE.textMain
hpCube.Font = Enum.Font.GothamBlack
hpCube.TextSize = 16
hpCube.Visible = false
hpCube.ZIndex = 30
hpCube.Parent = screenGui
Instance.new("UICorner", hpCube).CornerRadius = UDim.new(0, 12)

local hpStroke: UIStroke = Instance.new("UIStroke")
hpStroke.Color = Color3.fromRGB(255, 255, 255)
hpStroke.Thickness = 2.6
hpStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
hpStroke.Parent = hpCube

local hpGrad: UIGradient = Instance.new("UIGradient")
hpGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, PALETTE.accentRed),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 85, 255)),
	ColorSequenceKeypoint.new(1, PALETTE.accentBlue),
})
hpGrad.Rotation = 45
hpGrad.Parent = hpStroke

local dragging: boolean = false
local moved: boolean = false
local dragStart: Vector2 = Vector2.zero
local cubeStart: UDim2 = hpCube.Position

table.insert(connections, hpCube.InputBegan:Connect(function(inp: InputObject)
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		moved = false
		dragStart = Vector2.new(inp.Position.X, inp.Position.Y)
		cubeStart = hpCube.Position
	end
end))

table.insert(connections, UserInputService.InputChanged:Connect(function(inp: InputObject)
	if not dragging then return end
	if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
		local d: Vector2 = Vector2.new(inp.Position.X, inp.Position.Y) - dragStart
		if d.Magnitude >= 8 then moved = true end
		if moved then
			hpCube.Position = UDim2.new(cubeStart.X.Scale, cubeStart.X.Offset + d.X, cubeStart.Y.Scale, cubeStart.Y.Offset + d.Y)
		end
	end
end))

table.insert(connections, hpCube.InputEnded:Connect(function(inp: InputObject)
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
		if dragging and not moved then
			cfg.collapsed = false
			mainWin.Visible = true
			hpCube.Visible = false
		end
		dragging = false
		moved = false
	end
end))

hpBtn.MouseButton1Click:Connect(function()
	cfg.collapsed = true
	mainWin.Visible = false
	hpCube.Visible = true
end)

local function cleanup(): ()
	for _, c: RBXScriptConnection in ipairs(connections) do
		c:Disconnect()
	end
	table.clear(connections)
	clearAllEsp()
	cfg.speedBoost = false
	cfg.fullbright = false
	applyPlayerMods()
	Lighting.GlobalShadows = true
	pcall(function() espContainer:Destroy() end)
	pcall(function() screenGui:Destroy() end)
end

closeBtn.MouseButton1Click:Connect(cleanup)

table.insert(connections, RunService.RenderStepped:Connect(function(dt: number)
	stepAutoAim()
	if hpCube.Visible then
		hpGrad.Rotation = (hpGrad.Rotation + 90 * dt) % 360
	end
end))

table.insert(connections, RunService.Heartbeat:Connect(function()
	local myRole: TeamRole = detectRole(localPlayer)
	local rCol: Color3 = getRoleColor(myRole)
	rolePill.Text = if myRole == "Civilian" then "Civilian (Aim OFF)" else ("Role: " .. myRole)
	rolePill.TextColor3 = rCol
	roleDot.BackgroundColor3 = rCol

	applyPlayerMods()
	stepAutoInteract()

	local now: number = os.clock()
	if now - lastEspTick >= ESP_INTERVAL then
		lastEspTick = now
		refreshEsp()
	end
end))

env.__HEISTBLOX_V7_CLEANUP = cleanup
refreshEsp()
pushToast("HEISTBLOX V7 Pro Ready", PALETTE.accentBlue)
																									
