--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

export type TeamRole = "Criminal" | "Police" | "Civilian" | "None"

export type LootEntry = {
	instance: Instance,
	highlight: Highlight?,
	billboard: BillboardGui?,
}

export type PlayerEspEntry = {
	highlight: Highlight?,
	topBillboard: BillboardGui?,
	underBillboard: BillboardGui?,
}

export type HeistState = {
	activeCategory: string,
	lootEspEnabled: boolean,
	playerEspEnabled: boolean,
	showEquipment: boolean,
	aimbotEnabled: boolean,
	wallCheckEnabled: boolean,
	aimSmoothness: number,
	maxEspDistance: number,
	collapsed: boolean,
}
local localPlayer: Player = Players.LocalPlayer
local camera: Camera? = workspace.CurrentCamera

local WIKI_LOOT_ITEMS: { string } = {
	"Loose Cash", "Diamond Watch", "Silver Watch", "Golden Watch",
	"Watch", "Cash", "Money", "Gold", "Diamond", "Jewel",
	"Safe", "Vault", "ATM", "Cash Register", "Briefcase",
	"Laptop", "Phone", "Server", "Painting", "Keycard",
}

local WIKI_EQUIPMENT_ITEMS: { string } = {
	"M9", "M9 Pistol", "HK MP7", "MP7", "Pistol", "Rifle",
	"Shotgun", "SMG", "Barricade", "Drone", "Alarm",
	"Breaching Charge", "Smoke Grenade", "Incendiary Grenade",
	"Grenade", "Medkit", "Armor", "Keycard",
}

local state: HeistState = {
	activeCategory = "Visuals",
	lootEspEnabled = false,
	playerEspEnabled = true,
	showEquipment = true,
	aimbotEnabled = false,
	wallCheckEnabled = true,
	aimSmoothness = 0.25,
	maxEspDistance = 300,
	collapsed = false,
}

local env: { [any]: any } = (typeof(getgenv) == "function" and getgenv()) or _G
if typeof(env.__HEISTBLOX_V4_CLEANUP) == "function" then
	pcall(env.__HEISTBLOX_V4_CLEANUP)
end
local function normalizeToken(str: string): string
	return string.lower(string.gsub(str, "[%s_%-]", ""))
end

local function detectTeamRole(plr: Player): TeamRole
	local teamObj: Team? = plr.Team
	if teamObj then
		local tName: string = string.lower(teamObj.Name)
		if string.find(tName, "crim", 1, true) or string.find(tName, "rob", 1, true) then
			return "Criminal"
		end
		if string.find(tName, "pol", 1, true) or string.find(tName, "cop", 1, true) or string.find(tName, "swat", 1, true) then
			return "Police"
		end
		if string.find(tName, "civ", 1, true) or string.find(tName, "citizen", 1, true) or string.find(tName, "innocent", 1, true) then
			return "Civilian"
		end
	end

	local char: Model? = plr.Character
	if char then
		for k: string, v: any in pairs(char:GetAttributes()) do
			local lk: string = string.lower(k)
			if (lk == "team" or lk == "role") and type(v) == "string" then
				local lv: string = string.lower(v)
				if string.find(lv, "crim", 1, true) then return "Criminal" end
				if string.find(lv, "pol", 1, true) or string.find(lv, "cop", 1, true) then return "Police" end
				if string.find(lv, "civ", 1, true) then return "Civilian" end
			end
		end
	end

	return "None"
end

local function getRoleColor(role: TeamRole): Color3
	if role == "Criminal" then
		return Color3.fromRGB(255, 55, 65)
	end
	if role == "Police" then
		return Color3.fromRGB(55, 145, 255)
	end
	if role == "Civilian" then
		return Color3.fromRGB(240, 215, 75)
	end
	return Color3.fromRGB(175, 182, 196)
end

local function getEquipColorByRole(role: TeamRole): Color3
	if role == "Criminal" then
		return Color3.fromRGB(255, 125, 135)
	end
	if role == "Police" then
		return Color3.fromRGB(125, 200, 255)
	end
	if role == "Civilian" then
		return Color3.fromRGB(255, 235, 135)
	end
	return Color3.fromRGB(210, 216, 228)
end
local function matchWikiLoot(objName: string): string?
	local normObj: string = normalizeToken(objName)
	if #normObj < 2 then return nil end
	for _, itemName: string in ipairs(WIKI_LOOT_ITEMS) do
		local normTarget: string = normalizeToken(itemName)
		if normObj == normTarget or string.find(normObj, normTarget, 1, true) ~= nil then
			return itemName
		end
	end
	return nil
end

local function matchWikiEquipment(itemName: string): string
	local normItem: string = normalizeToken(itemName)
	for _, wikiGear: string in ipairs(WIKI_EQUIPMENT_ITEMS) do
		local normGear: string = normalizeToken(wikiGear)
		if normItem == normGear or string.find(normItem, normGear, 1, true) ~= nil then
			return wikiGear
		end
	end
	return itemName
end

local function pushUnique(list: { string }, value: string): ()
	for _, v: string in ipairs(list) do
		if v == value then return end
	end
	table.insert(list, value)
end

local function getPlayerEquipmentSummary(plr: Player): string
	local char: Model? = plr.Character
	local equipped: { string } = {}
	local inv: { string } = {}

	if char then
		for _, child: Instance in ipairs(char:GetChildren()) do
			if child:IsA("Tool") then
				pushUnique(equipped, matchWikiEquipment(child.Name))
			end
		end
	end

	local bp: Instance? = plr:FindFirstChildOfClass("Backpack")
	if bp then
		for _, item: Instance in ipairs(bp:GetChildren()) do
			if item:IsA("Tool") then
				pushUnique(inv, matchWikiEquipment(item.Name))
			end
		end
	end

	for _, folderName: string in ipairs({ "Inventory", "Equipment", "Gear", "Loadout", "Items" }) do
		local holder: Instance? = plr:FindFirstChild(folderName) or (char and char:FindFirstChild(folderName))
		if holder then
			for _, sub: Instance in ipairs(holder:GetDescendants()) do
				if sub:IsA("Tool") or sub:IsA("StringValue") then
					local label: string = if sub:IsA("StringValue") and #sub.Value > 0 then sub.Value else sub.Name
					pushUnique(inv, matchWikiEquipment(label))
				end
			end
		end
	end

	local out: { string } = {}
	table.insert(out, if #equipped > 0 then ("Hand: " .. table.concat(equipped, ", ")) else "Hand: None")
	if #inv > 0 then
		table.insert(out, "Bag: " .. table.concat(inv, ", "))
	end
	return table.concat(out, " | ")
		end
		local lootMap: { [Instance]: LootEntry } = {}
local playerMap: { [Player]: PlayerEspEntry } = {}
local connections: { RBXScriptConnection } = {}
local lastEspUpdate: number = 0

local function getGuiParent(): Instance
	if typeof(gethui) == "function" then
		local ok: boolean, hui: any = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
			return hui
		end
	end
	return localPlayer:WaitForChild("PlayerGui")
end

local espLayer: Folder = Instance.new("Folder")
espLayer.Name = "HeistBlox_EspLayer"
espLayer.Parent = getGuiParent()

local function getBasePart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then return inst end
	local container: Instance? = if inst:IsA("Model") then inst else inst.Parent
	if container and container:IsA("BasePart") then return container end
	if container and container:IsA("Model") then
		if container.PrimaryPart then return container.PrimaryPart end
		local p: Instance? = container:FindFirstChildWhichIsA("BasePart", true)
		return if p and p:IsA("BasePart") then p else nil
	end
	return nil
end

local function clearLootEsp(): ()
	for inst: Instance, entry: LootEntry in pairs(lootMap) do
		if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
		if entry.billboard then pcall(function() entry.billboard:Destroy() end) end
		lootMap[inst] = nil
	end
end

local function clearPlayerEsp(): ()
	for plr: Player, entry: PlayerEspEntry in pairs(playerMap) do
		if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
		if entry.topBillboard then pcall(function() entry.topBillboard:Destroy() end) end
		if entry.underBillboard then pcall(function() entry.underBillboard:Destroy() end) end
		playerMap[plr] = nil
	end
end

local function makeHighlight(adornee: Instance, color: Color3, name: string): Highlight
	local hl: Highlight = Instance.new("Highlight")
	hl.Name = name
	hl.Adornee = adornee
	hl.FillColor = color
	hl.OutlineColor = Color3.fromRGB(255, 255, 255)
	hl.FillTransparency = 0.45
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = espLayer
	return hl
				end
				local function createPlayerVisuals(
	char: Model,
	headOrRoot: BasePart,
	rootPart: BasePart,
	plr: Player,
	role: TeamRole
): PlayerEspEntry
	local roleColor: Color3 = getRoleColor(role)
	local equipColor: Color3 = getEquipColorByRole(role)
	local hl: Highlight = makeHighlight(char, roleColor, "RoleHL_" .. plr.Name)

	local topBb: BillboardGui = Instance.new("BillboardGui")
	topBb.Name = "RoleTopBB_" .. plr.Name
	topBb.Adornee = headOrRoot
	topBb.Size = UDim2.fromOffset(230, 24)
	topBb.StudsOffset = Vector3.new(0, 2.6, 0)
	topBb.AlwaysOnTop = true
	topBb.Parent = espLayer

	local nameLbl: TextLabel = Instance.new("TextLabel")
	nameLbl.Name = "PlayerName"
	nameLbl.Size = UDim2.fromScale(1, 1)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Text = "[" .. role .. "] " .. plr.DisplayName
	nameLbl.TextColor3 = roleColor
	nameLbl.TextStrokeTransparency = 0.15
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextSize = 12
	nameLbl.Parent = topBb

	local underBb: BillboardGui = Instance.new("BillboardGui")
	underBb.Name = "EquipUnderBB_" .. plr.Name
	underBb.Adornee = rootPart
	underBb.Size = UDim2.fromOffset(260, 28)
	underBb.StudsOffset = Vector3.new(0, -3.2, 0)
	underBb.AlwaysOnTop = true
	underBb.Parent = espLayer

	local eqLbl: TextLabel = Instance.new("TextLabel")
	eqLbl.Name = "EquipInfo"
	eqLbl.Size = UDim2.fromScale(1, 1)
	eqLbl.BackgroundTransparency = 1
	eqLbl.Text = ""
	eqLbl.TextColor3 = equipColor
	eqLbl.TextStrokeTransparency = 0.2
	eqLbl.Font = Enum.Font.GothamSemibold
	eqLbl.TextSize = 11
	eqLbl.TextWrapped = true
	eqLbl.Visible = state.showEquipment
	eqLbl.Parent = underBb

	return { highlight = hl, topBillboard = topBb, underBillboard = underBb }
end

local function refreshEsp(): ()
	camera = workspace.CurrentCamera or camera
	local myChar: Model? = localPlayer.Character
	local myRoot: BasePart? = if myChar then (myChar:FindFirstChild("HumanoidRootPart") :: BasePart?) else nil
	local myPos: Vector3 = if myRoot then myRoot.Position else (if camera then camera.CFrame.Position else Vector3.zero)

	clearPlayerEsp()
	if state.playerEspEnabled then
		for _, plr: Player in ipairs(Players:GetPlayers()) do
			if plr ~= localPlayer and plr.Character then
				local char: Model = plr.Character
				local hum: Humanoid? = char:FindFirstChildOfClass("Humanoid")
				local root: BasePart? = char:FindFirstChild("HumanoidRootPart") :: BasePart?
				local head: BasePart? = char:FindFirstChild("Head") :: BasePart?
				local anchor: BasePart? = head or root

				if anchor and root and (not hum or hum.Health > 0) then
					local dist: number = math.floor((root.Position - myPos).Magnitude)
					if dist <= state.maxEspDistance then
						local role: TeamRole = detectTeamRole(plr)
						local entry: PlayerEspEntry = createPlayerVisuals(char, anchor, root, plr, role)

						if entry.topBillboard then
							local nameLbl: TextLabel? = entry.topBillboard:FindFirstChild("PlayerName") :: TextLabel?
							if nameLbl then
								nameLbl.Text = "[" .. role .. "] " .. plr.DisplayName .. " (" .. tostring(dist) .. "m)"
								nameLbl.TextColor3 = getRoleColor(role)
							end
						end

						if entry.underBillboard then
							local eqLbl: TextLabel? = entry.underBillboard:FindFirstChild("EquipInfo") :: TextLabel?
							if eqLbl then
								eqLbl.Visible = state.showEquipment
								eqLbl.TextColor3 = getEquipColorByRole(role)
								eqLbl.Text = if state.showEquipment then getPlayerEquipmentSummary(plr) else ""
							end
						end

						playerMap[plr] = entry
					end
				end
			end
		end
	end

	clearLootEsp()
	if state.lootEspEnabled then
		for _, desc: Instance in ipairs(workspace:GetDescendants()) do
			if desc:IsA("Model") or desc:IsA("BasePart") then
				local lootName: string? = matchWikiLoot(desc.Name)
				local part: BasePart? = if lootName then getBasePart(desc) else nil
				if lootName and part then
					local dist: number = math.floor((part.Position - myPos).Magnitude)
					if dist <= state.maxEspDistance then
						local lColor: Color3 = if string.find(lootName, "Diamond")
							then Color3.fromRGB(80, 235, 255)
							elseif string.find(lootName, "Golden")
							then Color3.fromRGB(255, 205, 55)
							elseif string.find(lootName, "Silver")
							then Color3.fromRGB(205, 215, 230)
							else Color3.fromRGB(80, 240, 140)

						local hl: Highlight = makeHighlight(desc, lColor, "LootHL")
						local bb: BillboardGui = Instance.new("BillboardGui")
						bb.Name = "LootBB"
						bb.Adornee = part
						bb.Size = UDim2.fromOffset(160, 24)
						bb.StudsOffset = Vector3.new(0, 1.5, 0)
						bb.AlwaysOnTop = true
						bb.Parent = espLayer

						local txt: TextLabel = Instance.new("TextLabel")
						txt.Size = UDim2.fromScale(1, 1)
						txt.BackgroundTransparency = 1
						txt.Text = lootName .. " [" .. tostring(dist) .. "m]"
						txt.TextColor3 = lColor
						txt.TextStrokeTransparency = 0.2
						txt.Font = Enum.Font.GothamBold
						txt.TextSize = 12
						txt.Parent = bb

						lootMap[desc] = { highlight = hl, billboard = bb }
					end
				end
			end
		end
	end
										end
										local function canAutoAimTarget(myRole: TeamRole, targetPlr: Player, targetRole: TeamRole): boolean
	if targetPlr == localPlayer then
		return false
	end
	if myRole == "Civilian" or targetRole == "Civilian" then
		return false
	end
	if myRole == "Criminal" then
		return targetRole == "Police"
	end
	if myRole == "Police" then
		return targetRole == "Criminal"
	end
	return targetRole == "Criminal" or targetRole == "Police"
end

local function hasLineOfSight(origin: Vector3, targetPart: BasePart, targetChar: Model): boolean
	if not state.wallCheckEnabled then
		return true
	end

	local params: RaycastParams = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList: { Instance } = {}
	if localPlayer.Character then
		table.insert(ignoreList, localPlayer.Character)
	end
	params.FilterDescendantsInstances = ignoreList
	params.IgnoreWater = true

	local dir: Vector3 = targetPart.Position - origin
	local result: RaycastResult? = workspace:Raycast(origin, dir, params)
	if not result then
		return true
	end
	return result.Instance:IsDescendantOf(targetChar)
end

local function findBestEnemyTarget(): BasePart?
	camera = workspace.CurrentCamera or camera
	local activeCam: Camera? = camera
	if not activeCam then
		return nil
	end

	local myRole: TeamRole = detectTeamRole(localPlayer)
	if myRole == "Civilian" then
		return nil
	end

	local camPos: Vector3 = activeCam.CFrame.Position
	local screenCenter: Vector2 = Vector2.new(activeCam.ViewportSize.X * 0.5, activeCam.ViewportSize.Y * 0.5)
	local bestPart: BasePart? = nil
	local bestScore: number = math.huge

	for _, plr: Player in ipairs(Players:GetPlayers()) do
		if plr.Character then
			local targetRole: TeamRole = detectTeamRole(plr)
			if canAutoAimTarget(myRole, plr, targetRole) then
				local char: Model = plr.Character
				local hum: Humanoid? = char:FindFirstChildOfClass("Humanoid")
				local aimPart: BasePart? = (char:FindFirstChild("Head") :: BasePart?) or (char:FindFirstChild("HumanoidRootPart") :: BasePart?)

				if aimPart and (not hum or hum.Health > 0) then
					local worldDist: number = (aimPart.Position - camPos).Magnitude
					if worldDist <= state.maxEspDistance then
						local screenPt: Vector3, onScreen: boolean = activeCam:WorldToViewportPoint(aimPart.Position)
						if onScreen and screenPt.Z > 0 and hasLineOfSight(camPos, aimPart, char) then
							local pxDist: number = (Vector2.new(screenPt.X, screenPt.Y) - screenCenter).Magnitude
							local score: number = pxDist + (worldDist * 0.4)
							if score < bestScore then
								bestScore = score
								bestPart = aimPart
							end
						end
					end
				end
			end
		end
	end

	return bestPart
end

local function stepAutoAim(): ()
	if not state.aimbotEnabled then
		return
	end
	camera = workspace.CurrentCamera or camera
	local activeCam: Camera? = camera
	if not activeCam then
		return
	end

	local targetPart: BasePart? = findBestEnemyTarget()
	if not targetPart then
		return
	end

	local currentCf: CFrame = activeCam.CFrame
	local desiredCf: CFrame = CFrame.lookAt(currentCf.Position, targetPart.Position)
	local alpha: number = math.clamp(state.aimSmoothness, 0.05, 1)
	activeCam.CFrame = currentCf:Lerp(desiredCf, alpha)
										end
										local screenGui: ScreenGui = Instance.new("ScreenGui")
screenGui.Name = "HeistBlox_V4Gui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 1000
screenGui.Parent = getGuiParent()

local mainPanel: Frame = Instance.new("Frame")
mainPanel.Name = "MainPanel"
mainPanel.Size = UDim2.fromOffset(580, 340)
mainPanel.Position = UDim2.fromScale(0.17, 0.16)
mainPanel.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
mainPanel.BorderSizePixel = 0
mainPanel.Active = true
mainPanel.Draggable = true
mainPanel.Parent = screenGui
Instance.new("UICorner", mainPanel).CornerRadius = UDim.new(0, 14)

local panelStroke: UIStroke = Instance.new("UIStroke")
panelStroke.Color = Color3.fromRGB(62, 74, 102)
panelStroke.Thickness = 1.2
panelStroke.Parent = mainPanel

local sideBar: Frame = Instance.new("Frame")
sideBar.Size = UDim2.new(0, 165, 1, 0)
sideBar.BackgroundColor3 = Color3.fromRGB(22, 25, 33)
sideBar.BorderSizePixel = 0
sideBar.Parent = mainPanel
Instance.new("UICorner", sideBar).CornerRadius = UDim.new(0, 14)

local logoLbl: TextLabel = Instance.new("TextLabel")
logoLbl.Size = UDim2.new(1, -16, 0, 26)
logoLbl.Position = UDim2.fromOffset(12, 10)
logoLbl.BackgroundTransparency = 1
logoLbl.Text = "HEISTBLOX // HUB"
logoLbl.TextColor3 = Color3.fromRGB(95, 175, 255)
logoLbl.TextXAlignment = Enum.TextXAlignment.Left
logoLbl.Font = Enum.Font.GothamBlack
logoLbl.TextSize = 14
logoLbl.Parent = sideBar

local searchBox: TextBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -20, 0, 26)
searchBox.Position = UDim2.fromOffset(10, 38)
searchBox.BackgroundColor3 = Color3.fromRGB(33, 37, 49)
searchBox.PlaceholderText = "Search..."
searchBox.PlaceholderColor3 = Color3.fromRGB(130, 140, 160)
searchBox.Text = ""
searchBox.TextColor3 = Color3.fromRGB(235, 240, 250)
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 12
searchBox.ClearTextOnFocus = false
searchBox.Parent = sideBar
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 7)

local roleBadge: TextLabel = Instance.new("TextLabel")
roleBadge.Size = UDim2.new(1, -20, 0, 20)
roleBadge.Position = UDim2.fromOffset(10, 68)
roleBadge.BackgroundColor3 = Color3.fromRGB(30, 34, 46)
roleBadge.Text = "Role: Checking..."
roleBadge.TextColor3 = Color3.fromRGB(220, 226, 240)
roleBadge.Font = Enum.Font.GothamSemibold
roleBadge.TextSize = 11
roleBadge.Parent = sideBar
Instance.new("UICorner", roleBadge).CornerRadius = UDim.new(0, 6)

local navList: Frame = Instance.new("Frame")
navList.Size = UDim2.new(1, -16, 1, -98)
navList.Position = UDim2.fromOffset(8, 94)
navList.BackgroundTransparency = 1
navList.Parent = sideBar

local navLayout: UIListLayout = Instance.new("UIListLayout")
navLayout.Padding = UDim.new(0, 4)
navLayout.SortOrder = Enum.SortOrder.LayoutOrder
navLayout.Parent = navList

local bodyArea: Frame = Instance.new("Frame")
bodyArea.Size = UDim2.new(1, -178, 1, -16)
bodyArea.Position = UDim2.fromOffset(172, 8)
bodyArea.BackgroundTransparency = 1
bodyArea.Parent = mainPanel

local header: Frame = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 42)
header.BackgroundTransparency = 1
header.Parent = bodyArea

local titleTxt: TextLabel = Instance.new("TextLabel")
titleTxt.Size = UDim2.new(1, -72, 0, 22)
titleTxt.BackgroundTransparency = 1
titleTxt.Text = "Visuals"
titleTxt.TextColor3 = Color3.fromRGB(245, 248, 255)
titleTxt.TextXAlignment = Enum.TextXAlignment.Left
titleTxt.Font = Enum.Font.GothamBold
titleTxt.TextSize = 16
titleTxt.Parent = header

local subTxt: TextLabel = Instance.new("TextLabel")
subTxt.Size = UDim2.new(1, -72, 0, 16)
subTxt.Position = UDim2.fromOffset(0, 22)
subTxt.BackgroundTransparency = 1
subTxt.Text = "Role ESP • Gear Under Player • Wiki Loot • Safe Aimbot"
subTxt.TextColor3 = Color3.fromRGB(145, 155, 175)
subTxt.TextXAlignment = Enum.TextXAlignment.Left
subTxt.Font = Enum.Font.Gotham
subTxt.TextSize = 11
subTxt.Parent = header

local toHpBtn: TextButton = Instance.new("TextButton")
toHpBtn.Size = UDim2.fromOffset(30, 26)
toHpBtn.Position = UDim2.new(1, -64, 0, 6)
toHpBtn.BackgroundColor3 = Color3.fromRGB(34, 39, 52)
toHpBtn.Text = "HP"
toHpBtn.TextColor3 = Color3.fromRGB(120, 195, 255)
toHpBtn.Font = Enum.Font.GothamBlack
toHpBtn.TextSize = 11
toHpBtn.Parent = header
Instance.new("UICorner", toHpBtn).CornerRadius = UDim.new(0, 7)

local closeBtn: TextButton = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(28, 26)
closeBtn.Position = UDim2.new(1, -28, 0, 6)
closeBtn.BackgroundColor3 = Color3.fromRGB(68, 32, 38)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 135, 145)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Parent = header
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 7)

local cardsGrid: Frame = Instance.new("Frame")
cardsGrid.Size = UDim2.new(1, 0, 1, -50)
cardsGrid.Position = UDim2.fromOffset(0, 50)
cardsGrid.BackgroundTransparency = 1
cardsGrid.Parent = bodyArea

local cardA: Frame = Instance.new("Frame")
cardA.Size = UDim2.new(0.5, -5, 1, 0)
cardA.BackgroundColor3 = Color3.fromRGB(23, 26, 35)
cardA.BorderSizePixel = 0
cardA.Parent = cardsGrid
Instance.new("UICorner", cardA).CornerRadius = UDim.new(0, 10)
Instance.new("UIStroke", cardA).Color = Color3.fromRGB(42, 48, 64)

local cardB: Frame = Instance.new("Frame")
cardB.Size = UDim2.new(0.5, -5, 1, 0)
cardB.Position = UDim2.new(0.5, 5, 0, 0)
cardB.BackgroundColor3 = Color3.fromRGB(23, 26, 35)
cardB.BorderSizePixel = 0
cardB.Parent = cardsGrid
Instance.new("UICorner", cardB).CornerRadius = UDim.new(0, 10)
Instance.new("UIStroke", cardB).Color = Color3.fromRGB(42, 48, 64)

local function buildList(card: Frame, caption: string): Frame
	local cap: TextLabel = Instance.new("TextLabel")
	cap.Size = UDim2.new(1, -16, 0, 26)
	cap.Position = UDim2.fromOffset(10, 4)
	cap.BackgroundTransparency = 1
	cap.Text = caption
	cap.TextColor3 = Color3.fromRGB(165, 200, 255)
	cap.TextXAlignment = Enum.TextXAlignment.Left
	cap.Font = Enum.Font.GothamBold
	cap.TextSize = 12
	cap.Parent = card

	local holder: Frame = Instance.new("Frame")
	holder.Size = UDim2.new(1, -16, 1, -34)
	holder.Position = UDim2.fromOffset(8, 30)
	holder.BackgroundTransparency = 1
	holder.Parent = card

	local ul: UIListLayout = Instance.new("UIListLayout")
	ul.Padding = UDim.new(0, 6)
	ul.SortOrder = Enum.SortOrder.LayoutOrder
	ul.Parent = holder
	return holder
end

local espControls: Frame = buildList(cardA, "ROLE & LOOT ESP")
local aimControls: Frame = buildList(cardB, "SAFE AIM & RANGE")
										type SearchEntry = { label: string, frame: Frame }
local searchableRows: { SearchEntry } = {}

local function addToggle(parent: Frame, text: string, initVal: boolean, order: number, cb: (boolean) -> ()): ()
	local active: boolean = initVal
	local row: Frame = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundColor3 = Color3.fromRGB(31, 35, 47)
	row.BorderSizePixel = 0
	row.Parent = parent
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 8)

	local lbl: TextLabel = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -56, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = Color3.fromRGB(230, 235, 245)
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamSemibold
	lbl.TextSize = 12
	lbl.Parent = row

	local sw: TextButton = Instance.new("TextButton")
	sw.Size = UDim2.fromOffset(42, 22)
	sw.Position = UDim2.new(1, -48, 0.5, -11)
	sw.BackgroundColor3 = if active then Color3.fromRGB(65, 145, 255) else Color3.fromRGB(52, 58, 74)
	sw.Text = if active then "ON" else "OFF"
	sw.TextColor3 = Color3.fromRGB(255, 255, 255)
	sw.Font = Enum.Font.GothamBold
	sw.TextSize = 10
	sw.Parent = row
	Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)

	sw.MouseButton1Click:Connect(function()
		active = not active
		sw.Text = if active then "ON" else "OFF"
		sw.BackgroundColor3 = if active then Color3.fromRGB(65, 145, 255) else Color3.fromRGB(52, 58, 74)
		cb(active)
	end)

	table.insert(searchableRows, { label = string.lower(text), frame = row })
end

addToggle(espControls, "Role ESP", state.playerEspEnabled, 1, function(v: boolean)
	state.playerEspEnabled = v
	refreshEsp()
end)

addToggle(espControls, "Gear Under Player", state.showEquipment, 2, function(v: boolean)
	state.showEquipment = v
	refreshEsp()
end)

addToggle(espControls, "Loot ESP (Cash/Watch)", state.lootEspEnabled, 3, function(v: boolean)
	state.lootEspEnabled = v
	refreshEsp()
end)

addToggle(aimControls, "Auto Aim (No Civ)", state.aimbotEnabled, 1, function(v: boolean)
	state.aimbotEnabled = v
end)

addToggle(aimControls, "Wall Check (Raycast)", state.wallCheckEnabled, 2, function(v: boolean)
	state.wallCheckEnabled = v
end)

local distBox: Frame = Instance.new("Frame")
distBox.LayoutOrder = 3
distBox.Size = UDim2.new(1, 0, 0, 36)
distBox.BackgroundColor3 = Color3.fromRGB(31, 35, 47)
distBox.BorderSizePixel = 0
distBox.Parent = aimControls
Instance.new("UICorner", distBox).CornerRadius = UDim.new(0, 8)

local distLbl: TextLabel = Instance.new("TextLabel")
distLbl.Size = UDim2.new(0.55, -8, 1, 0)
distLbl.Position = UDim2.fromOffset(10, 0)
distLbl.BackgroundTransparency = 1
distLbl.Text = "Range: " .. tostring(state.maxEspDistance) .. "m"
distLbl.TextColor3 = Color3.fromRGB(230, 235, 245)
distLbl.TextXAlignment = Enum.TextXAlignment.Left
distLbl.Font = Enum.Font.GothamSemibold
distLbl.TextSize = 12
distLbl.Parent = distBox

local subRange: TextButton = Instance.new("TextButton")
subRange.Size = UDim2.fromOffset(34, 24)
subRange.Position = UDim2.new(1, -76, 0.5, -12)
subRange.BackgroundColor3 = Color3.fromRGB(48, 54, 70)
subRange.Text = "-25"
subRange.TextColor3 = Color3.fromRGB(245, 248, 255)
subRange.Font = Enum.Font.GothamBold
subRange.TextSize = 11
subRange.Parent = distBox

local addRange: TextButton = Instance.new("TextButton")
addRange.Size = UDim2.fromOffset(34, 24)
addRange.Position = UDim2.new(1, -38, 0.5, -12)
addRange.BackgroundColor3 = Color3.fromRGB(48, 54, 70)
addRange.Text = "+25"
addRange.TextColor3 = Color3.fromRGB(245, 248, 255)
addRange.Font = Enum.Font.GothamBold
addRange.TextSize = 11
addRange.Parent = distBox

local function changeRange(d: number): ()
	state.maxEspDistance = math.clamp(state.maxEspDistance + d, 50, 1000)
	distLbl.Text = "Range: " .. tostring(state.maxEspDistance) .. "m"
	refreshEsp()
end

subRange.MouseButton1Click:Connect(function() changeRange(-25) end)
addRange.MouseButton1Click:Connect(function() changeRange(25) end)
table.insert(searchableRows, { label = "range distance", frame = distBox })

table.insert(connections, searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local q: string = string.lower(searchBox.Text)
	for _, entry: SearchEntry in ipairs(searchableRows) do
		entry.frame.Visible = (q == "" or string.find(entry.label, q, 1, true) ~= nil)
	end
end))
														local hpCube: TextButton = Instance.new("TextButton")
hpCube.Name = "HP_Cube"
hpCube.Size = UDim2.fromOffset(52, 52)
hpCube.Position = UDim2.fromScale(0.05, 0.2)
hpCube.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
hpCube.BorderSizePixel = 0
hpCube.Text = "HP"
hpCube.TextColor3 = Color3.fromRGB(245, 248, 255)
hpCube.Font = Enum.Font.GothamBlack
hpCube.TextSize = 16
hpCube.Visible = false
hpCube.ZIndex = 25
hpCube.Parent = screenGui
Instance.new("UICorner", hpCube).CornerRadius = UDim.new(0, 10)

local hpStroke: UIStroke = Instance.new("UIStroke")
hpStroke.Color = Color3.fromRGB(255, 255, 255)
hpStroke.Thickness = 2.5
hpStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
hpStroke.Parent = hpCube

local hpGrad: UIGradient = Instance.new("UIGradient")
hpGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 45, 75)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(150, 75, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 145, 255)),
})
hpGrad.Rotation = 45
hpGrad.Parent = hpStroke

local dragging: boolean = false
local moved: boolean = false
local dragOrigin: Vector2 = Vector2.zero
local startOffset: UDim2 = hpCube.Position

table.insert(connections, hpCube.InputBegan:Connect(function(inp: InputObject)
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		moved = false
		dragOrigin = Vector2.new(inp.Position.X, inp.Position.Y)
		startOffset = hpCube.Position
	end
end))

table.insert(connections, UserInputService.InputChanged:Connect(function(inp: InputObject)
	if not dragging then return end
	if inp.UserInputType == Enum.UserInputType.MouseMovement or inp.UserInputType == Enum.UserInputType.Touch then
		local delta: Vector2 = Vector2.new(inp.Position.X, inp.Position.Y) - dragOrigin
		if delta.Magnitude >= 8 then moved = true end
		if moved then
			hpCube.Position = UDim2.new(startOffset.X.Scale, startOffset.X.Offset + delta.X, startOffset.Y.Scale, startOffset.Y.Offset + delta.Y)
		end
	end
end))

table.insert(connections, hpCube.InputEnded:Connect(function(inp: InputObject)
	if inp.UserInputType == Enum.UserInputType.MouseButton1 or inp.UserInputType == Enum.UserInputType.Touch then
		if dragging and not moved then
			state.collapsed = false
			mainPanel.Visible = true
			hpCube.Visible = false
		end
		dragging = false
		moved = false
	end
end))

toHpBtn.MouseButton1Click:Connect(function()
	state.collapsed = true
	mainPanel.Visible = false
	hpCube.Visible = true
end)

local categories: { string } = { "Visuals", "Loot", "Aimbot" }
local catButtons: { [string]: TextButton } = {}

local function selectCategory(catName: string): ()
	state.activeCategory = catName
	titleTxt.Text = catName
	for name: string, btn: TextButton in pairs(catButtons) do
		btn.BackgroundColor3 = if name == catName then Color3.fromRGB(45, 54, 74) else Color3.fromRGB(22, 25, 33)
		btn.TextColor3 = if name == catName then Color3.fromRGB(130, 195, 255) else Color3.fromRGB(175, 184, 200)
	end
	if catName == "Loot" then
		cardA.Position, cardA.Size, cardA.Visible, cardB.Visible = UDim2.fromScale(0, 0), UDim2.new(1, 0, 1, 0), true, false
	elseif catName == "Aimbot" then
		cardB.Position, cardB.Size, cardB.Visible, cardA.Visible = UDim2.fromScale(0, 0), UDim2.new(1, 0, 1, 0), true, false
	else
		cardA.Position, cardA.Size, cardB.Position, cardB.Size = UDim2.fromScale(0, 0), UDim2.new(0.5, -5, 1, 0), UDim2.new(0.5, 5, 0, 0), UDim2.new(0.5, -5, 1, 0)
		cardA.Visible, cardB.Visible = true, true
	end
end

for idx: number, catName: string in ipairs(categories) do
	local btn: TextButton = Instance.new("TextButton")
	btn.LayoutOrder = idx
	btn.Size = UDim2.new(1, 0, 0, 30)
	btn.BackgroundColor3 = if catName == state.activeCategory then Color3.fromRGB(45, 54, 74) else Color3.fromRGB(22, 25, 33)
	btn.Text = "  " .. catName
	btn.TextColor3 = if catName == state.activeCategory then Color3.fromRGB(130, 195, 255) else Color3.fromRGB(175, 184, 200)
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 12
	btn.Parent = navList
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)
	catButtons[catName] = btn
	btn.MouseButton1Click:Connect(function() selectCategory(catName) end)
																		end
																		local function cleanup(): ()
	for _, c: RBXScriptConnection in ipairs(connections) do
		c:Disconnect()
	end
	table.clear(connections)
	clearLootEsp()
	clearPlayerEsp()
	pcall(function() espLayer:Destroy() end)
	pcall(function() screenGui:Destroy() end)
end

closeBtn.MouseButton1Click:Connect(cleanup)

table.insert(connections, RunService.RenderStepped:Connect(function()
	stepAutoAim()
end))

table.insert(connections, RunService.Heartbeat:Connect(function()
	local myRole: TeamRole = detectTeamRole(localPlayer)
	roleBadge.Text = if myRole == "Civilian" then "Role: Civilian (Aim OFF)" else ("Role: " .. myRole)
	roleBadge.TextColor3 = getRoleColor(myRole)

	local now: number = os.clock()
	if now - lastEspUpdate >= 0.6 then
		lastEspUpdate = now
		refreshEsp()
	end
end))

env.__HEISTBLOX_V4_CLEANUP = cleanup
refreshEsp()
print("[HEISTBLOX V4] Loaded")
																			
