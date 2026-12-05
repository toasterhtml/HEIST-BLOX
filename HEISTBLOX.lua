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

local ESP_REFRESH_INTERVAL: number = 1.5
local TEXT_SHOW_DISTANCE: number = 35
local MAX_BILLBOARDS_PER_PASS: number = 12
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
	maxEspDistance = 250,
	collapsed = false,
}

local env: { [any]: any } = (typeof(getgenv) == "function" and getgenv()) or _G
if typeof(env.__HEISTBLOX_V5_CLEANUP) == "function" then
	pcall(env.__HEISTBLOX_V5_CLEANUP)
end
