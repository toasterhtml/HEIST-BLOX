--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

export type LootEntry = {
	instance: Instance,
	highlight: Highlight?,
	billboard: BillboardGui?,
}

export type PlayerEspEntry = {
	highlight: Highlight?,
	billboard: BillboardGui?,
}

export type HeistState = {
	activeCategory: string,
	lootEspEnabled: boolean,
	lootNamesOnly: boolean,
	playerEspEnabled: boolean,
	showEquipment: boolean,
	maxEspDistance: number,
	collapsed: boolean,
}
local localPlayer: Player = Players.LocalPlayer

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
	lootNamesOnly = false,
	playerEspEnabled = false,
	showEquipment = true,
	maxEspDistance = 250,
	collapsed = false,
}

local env: { [any]: any } = (typeof(getgenv) == "function" and getgenv()) or _G
if typeof(env.__HEISTBLOX_HP_CLEANUP) == "function" then
	pcall(env.__HEISTBLOX_HP_CLEANUP)
end
local lootMap: { [Instance]: LootEntry } = {}
local playerMap: { [Player]: PlayerEspEntry } = {}
local connections: { RBXScriptConnection } = {}
local lastRefresh: number = 0

local function normalizeToken(str: string): string
	return string.lower(string.gsub(str, "[%s_%-]", ""))
end

local function matchWikiLoot(objName: string): string?
	local normObj: string = normalizeToken(objName)
	if #normObj < 2 then
		return nil
	end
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

local function getBasePart(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	local container: Instance? = if inst:IsA("Model") then inst else inst.Parent
	if container and container:IsA("BasePart") then
		return container
	end
	if container and container:IsA("Model") then
		if container.PrimaryPart then
			return container.PrimaryPart
		end
		local part: Instance? = container:FindFirstChildWhichIsA("BasePart", true)
		return if part and part:IsA("BasePart") then part else nil
	end
	return nil
		end
		local function pushUnique(list: { string }, value: string): ()
	for _, existing: string in ipairs(list) do
		if existing == value then
			return
		end
	end
	table.insert(list, value)
end

local function getPlayerEquipmentSummary(plr: Player): string
	local char: Model? = plr.Character
	local equipped: { string } = {}
	local inventoryItems: { string } = {}

	if char then
		for _, child: Instance in ipairs(char:GetChildren()) do
			if child:IsA("Tool") then
				pushUnique(equipped, matchWikiEquipment(child.Name))
			end
		end
		for attrName: string, attrVal: any in pairs(char:GetAttributes()) do
			local lowerAttr: string = string.lower(attrName)
			if (string.find(lowerAttr, "equip", 1, true)
				or string.find(lowerAttr, "weapon", 1, true)
				or string.find(lowerAttr, "gear", 1, true)
				or string.find(lowerAttr, "slot", 1, true))
				and type(attrVal) == "string" and #attrVal > 0
			then
				pushUnique(equipped, matchWikiEquipment(attrVal))
			end
		end
	end

	local backpack: Instance? = plr:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, item: Instance in ipairs(backpack:GetChildren()) do
			if item:IsA("Tool") then
				pushUnique(inventoryItems, matchWikiEquipment(item.Name))
			end
		end
	end

	for _, folderName: string in ipairs({ "Inventory", "Equipment", "Gear", "Loadout", "Items" }) do
		local holder: Instance? = plr:FindFirstChild(folderName) or (char and char:FindFirstChild(folderName))
		if holder then
			for _, sub: Instance in ipairs(holder:GetDescendants()) do
				if sub:IsA("Tool") or sub:IsA("StringValue") or sub:IsA("BoolValue") then
					local label: string = if sub:IsA("StringValue") and #sub.Value > 0 then sub.Value else sub.Name
					pushUnique(inventoryItems, matchWikiEquipment(label))
				end
			end
		end
	end

	local sections: { string } = {}
	table.insert(sections, if #equipped > 0 then ("Equip: " .. table.concat(equipped, ", ")) else "Equip: None")
	if #inventoryItems > 0 then
		table.insert(sections, "Inv: " .. table.concat(inventoryItems, ", "))
	end
	return table.concat(sections, " | ")
				end
				local function destroyVisuals(hl: Highlight?, bb: BillboardGui?): ()
	if hl then
		pcall(function() hl:Destroy() end)
	end
	if bb then
		pcall(function() bb:Destroy() end)
	end
end

local function clearLootEsp(): ()
	for inst: Instance, entry: LootEntry in pairs(lootMap) do
		destroyVisuals(entry.highlight, entry.billboard)
		lootMap[inst] = nil
	end
end

local function clearPlayerEsp(): ()
	for plr: Player, entry: PlayerEspEntry in pairs(playerMap) do
		destroyVisuals(entry.highlight, entry.billboard)
		playerMap[plr] = nil
	end
end

local function createLootVisuals(inst: Instance, adornee: BasePart, labelText: string, color: Color3): LootEntry
	local hl: Highlight = Instance.new("Highlight")
	hl.Name = "HeistLoot_HL"
	hl.Adornee = if inst:IsA("Model") or inst:IsA("BasePart") then inst else adornee
	hl.FillColor = color
	hl.OutlineColor = Color3.fromRGB(255, 255, 255)
	hl.FillTransparency = 0.45
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = adornee

	local bb: BillboardGui = Instance.new("BillboardGui")
	bb.Name = "HeistLoot_BB"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(160, 26)
	bb.StudsOffset = Vector3.new(0, 1.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = adornee

	local txt: TextLabel = Instance.new("TextLabel")
	txt.Size = UDim2.fromScale(1, 1)
	txt.BackgroundTransparency = 1
	txt.Text = labelText
	txt.TextColor3 = color
	txt.TextStrokeTransparency = 0.2
	txt.Font = Enum.Font.GothamBold
	txt.TextSize = 12
	txt.Parent = bb

	return { instance = inst, highlight = hl, billboard = bb }
end

local function createPlayerVisuals(char: Model, headOrRoot: BasePart, plr: Player): PlayerEspEntry
	local hl: Highlight = Instance.new("Highlight")
	hl.Name = "HeistPlayer_HL"
	hl.Adornee = char
	hl.FillColor = Color3.fromRGB(70, 165, 255)
	hl.OutlineColor = Color3.fromRGB(220, 240, 255)
	hl.FillTransparency = 0.6
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = char

	local bb: BillboardGui = Instance.new("BillboardGui")
	bb.Name = "HeistPlayer_BB"
	bb.Adornee = headOrRoot
	bb.Size = UDim2.fromOffset(250, 44)
	bb.StudsOffset = Vector3.new(0, 2.9, 0)
	bb.AlwaysOnTop = true
	bb.Parent = headOrRoot

	local title: TextLabel = Instance.new("TextLabel")
	title.Name = "PlayerName"
	title.Size = UDim2.new(1, 0, 0.45, 0)
	title.BackgroundTransparency = 1
	title.Text = plr.DisplayName
	title.TextColor3 = Color3.fromRGB(130, 205, 255)
	title.TextStrokeTransparency = 0.2
	title.Font = Enum.Font.GothamBold
	title.TextSize = 12
	title.Parent = bb

	local equipLabel: TextLabel = Instance.new("TextLabel")
	equipLabel.Name = "EquipInfo"
	equipLabel.Size = UDim2.new(1, 0, 0.55, 0)
	equipLabel.Position = UDim2.fromScale(0, 0.45)
	equipLabel.BackgroundTransparency = 1
	equipLabel.Text = ""
	equipLabel.TextColor3 = Color3.fromRGB(255, 225, 120)
	equipLabel.TextStrokeTransparency = 0.25
	equipLabel.Font = Enum.Font.GothamSemibold
	equipLabel.TextSize = 11
	equipLabel.TextWrapped = true
	equipLabel.Visible = state.showEquipment
	equipLabel.Parent = bb

	return { highlight = hl, billboard = bb }
					end
					local function getGuiParent(): Instance
	if typeof(gethui) == "function" then
		local ok: boolean, hui: any = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
			return hui
		end
	end
	return localPlayer:WaitForChild("PlayerGui")
end

local screenGui: ScreenGui = Instance.new("ScreenGui")
screenGui.Name = "HeistBlox_HpGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 1000
screenGui.Parent = getGuiParent()

local window: Frame = Instance.new("Frame")
window.Name = "MainWindow"
window.Size = UDim2.fromOffset(560, 330)
window.Position = UDim2.fromScale(0.18, 0.16)
window.BackgroundColor3 = Color3.fromRGB(22, 23, 27)
window.BorderSizePixel = 0
window.Active = true
window.Draggable = true
window.Parent = screenGui
Instance.new("UICorner", window).CornerRadius = UDim.new(0, 12)

local winStroke: UIStroke = Instance.new("UIStroke")
winStroke.Color = Color3.fromRGB(52, 55, 65)
winStroke.Thickness = 1
winStroke.Parent = window

local sidebar: Frame = Instance.new("Frame")
sidebar.Size = UDim2.new(0, 155, 1, 0)
sidebar.BackgroundColor3 = Color3.fromRGB(27, 29, 34)
sidebar.BorderSizePixel = 0
sidebar.Parent = window
Instance.new("UICorner", sidebar).CornerRadius = UDim.new(0, 12)

local brandTitle: TextLabel = Instance.new("TextLabel")
brandTitle.Size = UDim2.new(1, -16, 0, 36)
brandTitle.Position = UDim2.fromOffset(12, 8)
brandTitle.BackgroundTransparency = 1
brandTitle.Text = "HEISTBLOX  HUB"
brandTitle.TextColor3 = Color3.fromRGB(115, 175, 255)
brandTitle.TextXAlignment = Enum.TextXAlignment.Left
brandTitle.Font = Enum.Font.GothamBold
brandTitle.TextSize = 14
brandTitle.Parent = sidebar

local searchBox: TextBox = Instance.new("TextBox")
searchBox.Size = UDim2.new(1, -20, 0, 28)
searchBox.Position = UDim2.fromOffset(10, 46)
searchBox.BackgroundColor3 = Color3.fromRGB(37, 40, 47)
searchBox.PlaceholderText = "Search..."
searchBox.PlaceholderColor3 = Color3.fromRGB(130, 136, 148)
searchBox.Text = ""
searchBox.TextColor3 = Color3.fromRGB(235, 238, 245)
searchBox.Font = Enum.Font.Gotham
searchBox.TextSize = 12
searchBox.ClearTextOnFocus = false
searchBox.Parent = sidebar
Instance.new("UICorner", searchBox).CornerRadius = UDim.new(0, 7)

local navHolder: Frame = Instance.new("Frame")
navHolder.Size = UDim2.new(1, -16, 1, -86)
navHolder.Position = UDim2.fromOffset(8, 82)
navHolder.BackgroundTransparency = 1
navHolder.Parent = sidebar

local navLayout: UIListLayout = Instance.new("UIListLayout")
navLayout.Padding = UDim.new(0, 4)
navLayout.SortOrder = Enum.SortOrder.LayoutOrder
navLayout.Parent = navHolder
					local contentArea: Frame = Instance.new("Frame")
contentArea.Name = "ContentArea"
contentArea.Size = UDim2.new(1, -165, 1, -16)
contentArea.Position = UDim2.fromOffset(160, 8)
contentArea.BackgroundTransparency = 1
contentArea.Parent = window

local headerBar: Frame = Instance.new("Frame")
headerBar.Size = UDim2.new(1, 0, 0, 42)
headerBar.BackgroundTransparency = 1
headerBar.Parent = contentArea

local sectionTitle: TextLabel = Instance.new("TextLabel")
sectionTitle.Size = UDim2.new(1, -70, 0, 22)
sectionTitle.BackgroundTransparency = 1
sectionTitle.Text = "Visuals"
sectionTitle.TextColor3 = Color3.fromRGB(240, 242, 248)
sectionTitle.TextXAlignment = Enum.TextXAlignment.Left
sectionTitle.Font = Enum.Font.GothamBold
sectionTitle.TextSize = 16
sectionTitle.Parent = headerBar

local sectionSub: TextLabel = Instance.new("TextLabel")
sectionSub.Size = UDim2.new(1, -70, 0, 16)
sectionSub.Position = UDim2.fromOffset(0, 22)
sectionSub.BackgroundTransparency = 1
sectionSub.Text = "Wiki Loot ESP, Player ESP & Inventory Gear"
sectionSub.TextColor3 = Color3.fromRGB(140, 146, 160)
sectionSub.TextXAlignment = Enum.TextXAlignment.Left
sectionSub.Font = Enum.Font.Gotham
sectionSub.TextSize = 11
sectionSub.Parent = headerBar

local collapseBtn: TextButton = Instance.new("TextButton")
collapseBtn.Size = UDim2.fromOffset(28, 26)
collapseBtn.Position = UDim2.new(1, -60, 0, 6)
collapseBtn.BackgroundColor3 = Color3.fromRGB(38, 41, 49)
collapseBtn.Text = "-"
collapseBtn.TextColor3 = Color3.fromRGB(235, 238, 245)
collapseBtn.Font = Enum.Font.GothamBold
collapseBtn.TextSize = 14
collapseBtn.Parent = headerBar

local closeBtn: TextButton = Instance.new("TextButton")
closeBtn.Size = UDim2.fromOffset(28, 26)
closeBtn.Position = UDim2.new(1, -28, 0, 6)
closeBtn.BackgroundColor3 = Color3.fromRGB(58, 34, 38)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 140, 145)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Parent = headerBar

local columnsHolder: Frame = Instance.new("Frame")
columnsHolder.Size = UDim2.new(1, 0, 1, -50)
columnsHolder.Position = UDim2.fromOffset(0, 50)
columnsHolder.BackgroundTransparency = 1
columnsHolder.Parent = contentArea

local leftCard: Frame = Instance.new("Frame")
leftCard.Size = UDim2.new(0.5, -5, 1, 0)
leftCard.BackgroundColor3 = Color3.fromRGB(28, 30, 36)
leftCard.BorderSizePixel = 0
leftCard.Parent = columnsHolder
Instance.new("UICorner", leftCard).CornerRadius = UDim.new(0, 9)

local rightCard: Frame = Instance.new("Frame")
rightCard.Size = UDim2.new(0.5, -5, 1, 0)
rightCard.Position = UDim2.new(0.5, 5, 0, 0)
rightCard.BackgroundColor3 = Color3.fromRGB(28, 30, 36)
rightCard.BorderSizePixel = 0
rightCard.Parent = columnsHolder
Instance.new("UICorner", rightCard).CornerRadius = UDim.new(0, 9)

local function makeCardList(parentCard: Frame, cardTitleText: string): Frame
	local hdr: TextLabel = Instance.new("TextLabel")
	hdr.Size = UDim2.new(1, -16, 0, 28)
	hdr.Position = UDim2.fromOffset(10, 4)
	hdr.BackgroundTransparency = 1
	hdr.Text = cardTitleText
	hdr.TextColor3 = Color3.fromRGB(220, 225, 238)
	hdr.TextXAlignment = Enum.TextXAlignment.Left
	hdr.Font = Enum.Font.GothamBold
	hdr.TextSize = 13
	hdr.Parent = parentCard

	local list: Frame = Instance.new("Frame")
	list.Size = UDim2.new(1, -16, 1, -36)
	list.Position = UDim2.fromOffset(8, 32)
	list.BackgroundTransparency = 1
	list.Parent = parentCard

	local ul: UIListLayout = Instance.new("UIListLayout")
	ul.Padding = UDim.new(0, 6)
	ul.SortOrder = Enum.SortOrder.LayoutOrder
	ul.Parent = list
	return list
end

local lootList: Frame = makeCardList(leftCard, "Loot ESP (Wiki)")
local playerList: Frame = makeCardList(rightCard, "Player & Gear ESP")
					type RowItem = { label: string, frame: Frame }
local allRows: { RowItem } = {}

local function addSwitchRow(parent: Frame, titleText: string, initialValue: boolean, order: number, onChanged: (val: boolean) -> ()): ()
	local active: boolean = initialValue

	local row: Frame = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 34)
	row.BackgroundColor3 = Color3.fromRGB(35, 38, 46)
	row.BorderSizePixel = 0
	row.Parent = parent
	Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

	local lbl: TextLabel = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -56, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = titleText
	lbl.TextColor3 = Color3.fromRGB(225, 229, 238)
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Font = Enum.Font.GothamSemibold
	lbl.TextSize = 12
	lbl.Parent = row

	local pill: TextButton = Instance.new("TextButton")
	pill.Size = UDim2.fromOffset(42, 22)
	pill.Position = UDim2.new(1, -48, 0.5, -11)
	pill.BackgroundColor3 = if active then Color3.fromRGB(75, 145, 255) else Color3.fromRGB(56, 60, 72)
	pill.Text = if active then "ON" else "OFF"
	pill.TextColor3 = Color3.fromRGB(255, 255, 255)
	pill.Font = Enum.Font.GothamBold
	pill.TextSize = 10
	pill.Parent = row
	Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)

	pill.MouseButton1Click:Connect(function()
		active = not active
		pill.Text = if active then "ON" else "OFF"
		pill.BackgroundColor3 = if active then Color3.fromRGB(75, 145, 255) else Color3.fromRGB(56, 60, 72)
		onChanged(active)
	end)

	table.insert(allRows, { label = string.lower(titleText), frame = row })
end

addSwitchRow(lootList, "Loot ESP (Cash/Watches)", state.lootEspEnabled, 1, function(val: boolean)
	state.lootEspEnabled = val
	refreshEsp()
end)

addSwitchRow(lootList, "Hide Distance on Loot", state.lootNamesOnly, 2, function(val: boolean)
	state.lootNamesOnly = val
	refreshEsp()
end)

addSwitchRow(playerList, "Player ESP", state.playerEspEnabled, 1, function(val: boolean)
	state.playerEspEnabled = val
	refreshEsp()
end)

addSwitchRow(playerList, "Show Inv & Equipped Gear", state.showEquipment, 2, function(val: boolean)
	state.showEquipment = val
	refreshEsp()
end)

local distRow: Frame = Instance.new("Frame")
distRow.LayoutOrder = 3
distRow.Size = UDim2.new(1, 0, 0, 36)
distRow.BackgroundColor3 = Color3.fromRGB(35, 38, 46)
distRow.BorderSizePixel = 0
distRow.Parent = playerList
Instance.new("UICorner", distRow).CornerRadius = UDim.new(0, 7)

local distText: TextLabel = Instance.new("TextLabel")
distText.Size = UDim2.new(0.55, -8, 1, 0)
distText.Position = UDim2.fromOffset(10, 0)
distText.BackgroundTransparency = 1
distText.Text = "Max Dist: " .. tostring(state.maxEspDistance) .. "m"
distText.TextColor3 = Color3.fromRGB(225, 229, 238)
distText.TextXAlignment = Enum.TextXAlignment.Left
distText.Font = Enum.Font.GothamSemibold
distText.TextSize = 12
distText.Parent = distRow

local minusDist: TextButton = Instance.new("TextButton")
minusDist.Size = UDim2.fromOffset(34, 24)
minusDist.Position = UDim2.new(1, -76, 0.5, -12)
minusDist.BackgroundColor3 = Color3.fromRGB(52, 56, 68)
minusDist.Text = "-25"
minusDist.TextColor3 = Color3.fromRGB(240, 242, 248)
minusDist.Font = Enum.Font.GothamBold
minusDist.TextSize = 11
minusDist.Parent = distRow

local plusDist: TextButton = Instance.new("TextButton")
plusDist.Size = UDim2.fromOffset(34, 24)
plusDist.Position = UDim2.new(1, -38, 0.5, -12)
plusDist.BackgroundColor3 = Color3.fromRGB(52, 56, 68)
plusDist.Text = "+25"
plusDist.TextColor3 = Color3.fromRGB(240, 242, 248)
plusDist.Font = Enum.Font.GothamBold
plusDist.TextSize = 11
plusDist.Parent = distRow

local function stepDistance(delta: number): ()
	state.maxEspDistance = math.clamp(state.maxEspDistance + delta, 50, 1000)
	distText.Text = "Max Dist: " .. tostring(state.maxEspDistance) .. "m"
	refreshEsp()
end

minusDist.MouseButton1Click:Connect(function() stepDistance(-25) end)
plusDist.MouseButton1Click:Connect(function() stepDistance(25) end)
table.insert(allRows, { label = "max dist distance", frame = distRow })

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	local q: string = string.lower(searchBox.Text)
	for _, item: RowItem in ipairs(allRows) do
		item.frame.Visible = (q == "" or string.find(item.label, q, 1, true) ~= nil)
	end
end)
									local function attachDragOrTap(target: GuiObject, onTap: () -> (), threshold: number?): ()
	local dragThreshold: number = threshold or 8
	local dragging: boolean = false
	local moved: boolean = false
	local dragStart: Vector2 = Vector2.zero
	local startPos: UDim2 = target.Position

	table.insert(connections, target.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			moved = false
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			startPos = target.Position
		end
	end))

	table.insert(connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			local cur: Vector2 = Vector2.new(input.Position.X, input.Position.Y)
			local delta: Vector2 = cur - dragStart
			if delta.Magnitude >= dragThreshold then
				moved = true
			end
			if moved then
				target.Position = UDim2.new(
					startPos.X.Scale,
					startPos.X.Offset + delta.X,
					startPos.Y.Scale,
					startPos.Y.Offset + delta.Y
				)
			end
		end
	end))

	table.insert(connections, target.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			if dragging and not moved then
				onTap()
			end
			dragging = false
			moved = false
		end
	end))
end

local hpCube: TextButton = Instance.new("TextButton")
hpCube.Name = "HP_CubeToggle"
hpCube.Size = UDim2.fromOffset(52, 52)
hpCube.Position = UDim2.fromScale(0.05, 0.2)
hpCube.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
hpCube.BorderSizePixel = 0
hpCube.Text = "HP"
hpCube.TextColor3 = Color3.fromRGB(245, 248, 255)
hpCube.Font = Enum.Font.GothamBlack
hpCube.TextSize = 16
hpCube.Visible = false
hpCube.ZIndex = 20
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
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(155, 75, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 145, 255)),
})
hpGrad.Rotation = 45
hpGrad.Parent = hpStroke

local function setMenuCollapsed(collapsed: boolean): ()
	state.collapsed = collapsed
	window.Visible = not collapsed
	hpCube.Visible = collapsed
end

collapseBtn.MouseButton1Click:Connect(function()
	setMenuCollapsed(true)
end)

attachDragOrTap(hpCube, function()
	setMenuCollapsed(false)
end, 8)
									local categories: { string } = { "Visuals", "Loot", "Players" }
local catButtons: { [string]: TextButton } = {}

local function selectCategory(catName: string): ()
	state.activeCategory = catName
	sectionTitle.Text = catName
	for name: string, btn: TextButton in pairs(catButtons) do
		btn.BackgroundColor3 = if name == catName then Color3.fromRGB(45, 52, 68) else Color3.fromRGB(27, 29, 34)
		btn.TextColor3 = if name == catName then Color3.fromRGB(130, 190, 255) else Color3.fromRGB(175, 180, 192)
	end
	if catName == "Loot" then
		leftCard.Position, leftCard.Size, leftCard.Visible, rightCard.Visible = UDim2.fromScale(0, 0), UDim2.new(1, 0, 1, 0), true, false
	elseif catName == "Players" then
		rightCard.Position, rightCard.Size, rightCard.Visible, leftCard.Visible = UDim2.fromScale(0, 0), UDim2.new(1, 0, 1, 0), true, false
	else
		leftCard.Position, leftCard.Size, rightCard.Position, rightCard.Size = UDim2.fromScale(0, 0), UDim2.new(0.5, -5, 1, 0), UDim2.new(0.5, 5, 0, 0), UDim2.new(0.5, -5, 1, 0)
		leftCard.Visible, rightCard.Visible = true, true
	end
end

for idx: number, catName: string in ipairs(categories) do
	local btn: TextButton = Instance.new("TextButton")
	btn.LayoutOrder = idx
	btn.Size = UDim2.new(1, 0, 0, 30)
	btn.BackgroundColor3 = if catName == state.activeCategory then Color3.fromRGB(45, 52, 68) else Color3.fromRGB(27, 29, 34)
	btn.Text = "  " .. catName
	btn.TextColor3 = if catName == state.activeCategory then Color3.fromRGB(130, 190, 255) else Color3.fromRGB(175, 180, 192)
	btn.TextXAlignment = Enum.TextXAlignment.Left
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 12
	btn.Parent = navHolder
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)
	catButtons[catName] = btn
	btn.MouseButton1Click:Connect(function() selectCategory(catName) end)
end

local function cleanup(): ()
	for _, conn: RBXScriptConnection in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
	clearLootEsp()
	clearPlayerEsp()
	pcall(function() screenGui:Destroy() end)
end

closeBtn.MouseButton1Click:Connect(cleanup)

table.insert(connections, RunService.Heartbeat:Connect(function()
	if not state.lootEspEnabled and not state.playerEspEnabled then
		return
	end
	local now: number = os.clock()
	if now - lastRefresh >= 0.75 then
		lastRefresh = now
		refreshEsp()
	end
end))

env.__HEISTBLOX_HP_CLEANUP = cleanup
print("[HEISTBLOX HP] Loaded")
													
