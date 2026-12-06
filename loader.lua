--!strict
local Players: Players = game:GetService("Players")
local HttpService: HttpService = game:GetService("HttpService")

local localPlayer: Player = Players.LocalPlayer
local env: { [any]: any } = (typeof(getgenv) == "function" and getgenv()) or _G

local function findLoadstring(): ((string, string?) -> ((...any) -> ...any)?, string?)?
	if type(loadstring) == "function" then
		return loadstring
	end
	for k: any, v: any in pairs(env) do
		if type(k) == "string" and string.find(string.lower(k), "loadstring", 1, true) and type(v) == "function" then
			return v
		end
	end
	return nil
end

local function findHttpGet(): ((string) -> string)?
	local ok: boolean, fn: any = pcall(function()
		return game.HttpGet
	end)
	if ok and type(fn) == "function" then
		return function(u: string): string
			return game:HttpGet(u)
		end
	end

	local reqFn: any = (typeof(request) == "function" and request)
		or (typeof(http_request) == "function" and http_request)
		or (type(env.request) == "function" and env.request)
		or (type(env.http_request) == "function" and env.http_request)
		or (syn and typeof(syn.request) == "function" and syn.request)

	if type(reqFn) == "function" then
		return function(u: string): string
			local rOk: boolean, res: any = pcall(reqFn, { Url = u, Method = "GET" })
			if rOk and type(res) == "table" and type(res.Body) == "string" then
				return res.Body
			end
			return ""
		end
	end

	return nil
end

local ls = findLoadstring()
local hg = findHttpGet()
print("Found loadstring:", ls ~= nil, "| Found HTTP getter:", hg ~= nil)
