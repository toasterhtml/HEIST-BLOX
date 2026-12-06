--!strict
local Players: Players = game:GetService("Players")
local HttpService: HttpService = game:GetService("HttpService")

export type PlatBoostConfig = {
	serviceId: string,
	secret: string,
}

local localPlayer: Player = Players.LocalPlayer
local envLoader: { [any]: any } = (typeof(getgenv) == "function" and getgenv()) or _G

local DEFAULT_SERVICE_ID: string = "38863"
local DEFAULT_SECRET: string = "8e116f3b-1f57-4ed1-b59e-859aee2cdcca"
local SECRET_FILE_PATH: string = "config/platboost_secret.txt"
local KEY_CACHE_FILE: string = "config/platboost_key.txt"
local MAIN_SCRIPT_URL: string = "https://raw.githubusercontent.com/toasterhtml/HEISTBLOX/main/script.lua"

local function readSecretFile(): PlatBoostConfig
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local okE: boolean, exists: any = pcall(isfile, SECRET_FILE_PATH)
		if okE and exists == true then
			local okR: boolean, raw: any = pcall(readfile, SECRET_FILE_PATH)
			if okR and type(raw) == "string" then
				local sid: string? = string.match(raw, "SERVICE_ID%s*=%s*([^\r\n]+)")
				local sec: string? = string.match(raw, "SECRET%s*=%s*([^\r\n]+)")
				if sid and sec and #string.gsub(sec, "%s+", "") > 0 then
					return {
						serviceId = string.gsub(sid, "%s+", ""),
						secret = string.gsub(sec, "%s+", ""),
					}
				end
			end
		end
	end
	return {
		serviceId = DEFAULT_SERVICE_ID,
		secret = DEFAULT_SECRET,
	}
end

local function httpPostJson(url: string, payload: { [string]: any }): (boolean, string)
	local body: string = HttpService:JSONEncode(payload)
	local reqFn: any = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (syn and typeof(syn.request) == "function" and syn.request)

	if type(reqFn) == "function" then
		local ok: boolean, res: any = pcall(reqFn, {
			Url = url,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = body,
		})
		if ok and type(res) == "table" and type(res.Body) == "string" then
			return true, res.Body
		end
	end
	return false, ""
end

local function verifyPlatBoostKey(userKey: string): boolean
	local trimmed: string = string.gsub(userKey, "%s+", "")
	if #trimmed < 4 then
		return false
	end

	local cfgFile: PlatBoostConfig = readSecretFile()
	local okHttp: boolean, rawBody: string = httpPostJson("https://api.platboost.com/v1/keys/verify", {
		service_id = tonumber(cfgFile.serviceId) or cfgFile.serviceId,
		secret = cfgFile.secret,
		key = trimmed,
		hwid = tostring(localPlayer.UserId),
	})

	if not okHttp or #rawBody == 0 then
		return false
	end

	local okDec: boolean, decoded: any = pcall(function()
		return HttpService:JSONDecode(rawBody)
	end)

	if okDec and type(decoded) == "table" then
		if decoded.valid == true or decoded.success == true then
			return true
		end
		if type(decoded.data) == "table" and (decoded.data.valid == true or decoded.data.active == true) then
			return true
		end
	end

	return false
end
local function loadCachedKey(): string
	if typeof(isfile) == "function" and typeof(readfile) == "function" then
		local okE: boolean, ex: any = pcall(isfile, KEY_CACHE_FILE)
		if okE and ex == true then
			local okR: boolean, txt: any = pcall(readfile, KEY_CACHE_FILE)
			if okR and type(txt) == "string" then
				return string.gsub(txt, "%s+", "")
			end
		end
	end
	return ""
end

local function saveCachedKey(k: string): ()
	if typeof(makefolder) == "function" then
		pcall(makefolder, "config")
	end
	if typeof(writefile) == "function" then
		pcall(writefile, KEY_CACHE_FILE, k)
	end
end

local function launchProtectedMain(): ()
	local token: string = HttpService:GenerateGUID(false)
	envLoader.__HB_LOADER_TOKEN = token
	envLoader.__HB_LOADER_SIG = tostring(game.PlaceId) .. ":" .. tostring(game.JobId) .. ":" .. token

	local okFetch: boolean, code: any = pcall(function()
		return game:HttpGet(MAIN_SCRIPT_URL)
	end)
	if not okFetch or type(code) ~= "string" or #code < 20 then
		warn("[HEISTBLOX Loader] Failed to fetch script.lua")
		return
	end

	local fn: ((...any) -> ...any)? = loadstring(code)
	if not fn then
		warn("[HEISTBLOX Loader] Failed to compile script.lua")
		return
	end
	task.spawn(fn)
end

local guiParent: Instance = if typeof(gethui) == "function"
	then (pcall(gethui) and gethui() or localPlayer:WaitForChild("PlayerGui"))
	else localPlayer:WaitForChild("PlayerGui")

local gui: ScreenGui = Instance.new("ScreenGui")
gui.Name = "PlatBoost_LoaderGui"
gui.ResetOnSpawn = false
gui.Parent = guiParent

local frame: Frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(340, 175)
frame.Position = UDim2.fromScale(0.35, 0.32)
frame.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)
Instance.new("UIStroke", frame).Color = Color3.fromRGB(70, 145, 255)

local title: TextLabel = Instance.new("TextLabel")
title.Size = UDim2.new(1, -24, 0, 28)
title.Position = UDim2.fromOffset(12, 10)
title.BackgroundTransparency = 1
title.Text = "PLATBOOST KEY LOADER (#38863)"
title.TextColor3 = Color3.fromRGB(240, 246, 255)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBlack
title.TextSize = 13
title.Parent = frame

local box: TextBox = Instance.new("TextBox")
box.Size = UDim2.new(1, -24, 0, 34)
box.Position = UDim2.fromOffset(12, 46)
box.BackgroundColor3 = Color3.fromRGB(25, 30, 42)
box.PlaceholderText = "Enter PlatBoost Key..."
box.Text = loadCachedKey()
box.TextColor3 = Color3.fromRGB(255, 255, 255)
box.Font = Enum.Font.Gotham
box.TextSize = 12
box.ClearTextOnFocus = false
box.Parent = frame
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 8)

local status: TextLabel = Instance.new("TextLabel")
status.Size = UDim2.new(1, -24, 0, 20)
status.Position = UDim2.fromOffset(12, 86)
status.BackgroundTransparency = 1
status.Text = "Status: Waiting for key"
status.TextColor3 = Color3.fromRGB(150, 165, 190)
status.TextXAlignment = Enum.TextXAlignment.Left
status.Font = Enum.Font.GothamSemibold
status.TextSize = 11
status.Parent = frame

local verifyBtn: TextButton = Instance.new("TextButton")
verifyBtn.Size = UDim2.new(1, -24, 0, 36)
verifyBtn.Position = UDim2.fromOffset(12, 118)
verifyBtn.BackgroundColor3 = Color3.fromRGB(60, 145, 255)
verifyBtn.Text = "VERIFY & LOAD"
verifyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
verifyBtn.Font = Enum.Font.GothamBold
verifyBtn.TextSize = 12
verifyBtn.Parent = frame
Instance.new("UICorner", verifyBtn).CornerRadius = UDim.new(0, 8)

verifyBtn.MouseButton1Click:Connect(function()
	status.Text = "Status: Checking key..."
	status.TextColor3 = Color3.fromRGB(255, 215, 90)
	if verifyPlatBoostKey(box.Text) then
		saveCachedKey(string.gsub(box.Text, "%s+", ""))
		status.Text = "Status: Valid! Launching script.lua..."
		status.TextColor3 = Color3.fromRGB(90, 240, 140)
		task.wait(0.25)
		pcall(function() gui:Destroy() end)
		launchProtectedMain()
	else
		status.Text = "Status: Invalid key or API error"
		status.TextColor3 = Color3.fromRGB(255, 80, 95)
	end
end)
	
