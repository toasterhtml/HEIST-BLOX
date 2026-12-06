--!strict
local Players: Players = game:GetService("Players")
local HttpService: HttpService = game:GetService("HttpService")

local localPlayer: Player = Players.LocalPlayer
local envLoader: { [any]: any } = (typeof(getgenv) == "function" and getgenv()) or _G

local DEFAULT_SERVICE_ID: string = "38863"
local SECRET_URL: string = "https://raw.githubusercontent.com/toasterhtml/HEISTBLOX/refs/heads/main/config/platboost_secret.txt"
local MAIN_SCRIPT_URL: string = "local MAIN_SCRIPT_URL: string = "https://raw.githubusercontent.com/toasterhtml/HEIST-BLOX/refs/heads/main/script.lua"
"

local function fetchRepoSecret(): (string, string)
	local ok: boolean, raw: any = pcall(function()
		return game:HttpGet(SECRET_URL)
	end)
	if ok and type(raw) == "string" then
		local sid: string? = string.match(raw, "SERVICE_ID%s*=%s*([^\r\n]+)")
		local sec: string? = string.match(raw, "SECRET%s*=%s*([^\r\n]+)")
		if sid and sec and #string.gsub(sec, "%s+", "") > 0 then
			return string.gsub(sid, "%s+", ""), string.gsub(sec, "%s+", "")
		end
	end
	return DEFAULT_SERVICE_ID, ""
end

local function verifyKey(userKey: string): boolean
	local trimmed: string = string.gsub(userKey, "%s+", "")
	if #trimmed < 4 then return false end

	local serviceId: string, secretVal: string = fetchRepoSecret()
	local reqFn: any = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (syn and typeof(syn.request) == "function" and syn.request)
	if type(reqFn) ~= "function" then return false end

	local ok: boolean, res: any = pcall(reqFn, {
		Url = "https://api.platboost.com/v1/keys/verify",
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = HttpService:JSONEncode({
			service_id = tonumber(serviceId) or serviceId,
			secret = secretVal,
			key = trimmed,
			hwid = tostring(localPlayer.UserId),
		}),
	})
	if not ok or type(res) ~= "table" or type(res.Body) ~= "string" then return false end

	local okDec: boolean, decoded: any = pcall(function()
		return HttpService:JSONDecode(res.Body)
	end)
	if okDec and type(decoded) == "table" then
		return decoded.valid == true
			or decoded.success == true
			or (type(decoded.data) == "table" and (decoded.data.valid == true or decoded.data.active == true))
	end
	return false
end
local function launchMain(): ()
	local token: string = HttpService:GenerateGUID(false)
	envLoader.__HB_LOADER_TOKEN = token
	envLoader.__HB_LOADER_SIG = tostring(game.PlaceId) .. ":" .. tostring(game.JobId) .. ":" .. token

	local okFetch: boolean, code: any = pcall(function()
		return game:HttpGet(MAIN_SCRIPT_URL)
	end)
	if not okFetch or type(code) ~= "string" or #code < 20 then
		warn("[Loader] Failed to fetch script.lua")
		return
	end

	local fn: ((...any) -> ...any)? = loadstring(code)
	if fn then task.spawn(fn) end
end

local parentGui: Instance = if typeof(gethui) == "function"
	then (pcall(gethui) and gethui() or localPlayer:WaitForChild("PlayerGui"))
	else localPlayer:WaitForChild("PlayerGui")

local gui: ScreenGui = Instance.new("ScreenGui")
gui.Name = "PlatBoost_Loader"
gui.ResetOnSpawn = false
gui.Parent = parentGui

local box: TextBox = Instance.new("TextBox")
box.Size = UDim2.fromOffset(260, 34)
box.Position = UDim2.fromScale(0.35, 0.35)
box.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
box.PlaceholderText = "Enter PlatBoost Key..."
box.TextColor3 = Color3.fromRGB(255, 255, 255)
box.Font = Enum.Font.Gotham
box.TextSize = 12
box.Parent = gui
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)

local btn: TextButton = Instance.new("TextButton")
btn.Size = UDim2.fromOffset(260, 34)
btn.Position = UDim2.fromScale(0.35, 0.35) + UDim2.fromOffset(0, 42)
btn.BackgroundColor3 = Color3.fromRGB(60, 145, 255)
btn.Text = "VERIFY & LAUNCH"
btn.TextColor3 = Color3.fromRGB(255, 255, 255)
btn.Font = Enum.Font.GothamBold
btn.TextSize = 12
btn.Parent = gui
Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

btn.MouseButton1Click:Connect(function()
	if verifyKey(box.Text) then
		pcall(function() gui:Destroy() end)
		launchMain()
	else
		btn.Text = "INVALID KEY — TRY AGAIN"
	end
end)
	
