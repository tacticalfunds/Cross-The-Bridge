--!strict
-- Builds the live config: BridgeCore.Config defaults overridden by attributes
-- on ServerScriptService.BridgeSettings (Configuration). Attribute changes
-- apply live. Nested keys use "Table_Key" (e.g. Abilities_Smokes, Targeting_RunnerPressure).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Defaults = require(ReplicatedStorage:WaitForChild("BridgeCore"):WaitForChild("Config"))

local OPTIONAL_NUMBERS = { BlastStrength = true }

local ConfigLoader = {}

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in pairs(t) do
		c[k] = deepCopy(v)
	end
	return c
end

local function apply(config: any, name: string, value: any)
	local tableName, key = string.match(name, "^(%w+)_(%w+)$")
	local target, field = config, name
	if tableName and type(config[tableName]) == "table" then
		target, field = config[tableName], key
	end
	local current = target[field]
	if current == nil then
		if OPTIONAL_NUMBERS[field] and (type(value) == "number" or value == nil) then
			target[field] = value
		end
		return
	end
	if type(current) == type(value) then
		if type(value) == "number" and (value ~= value or value == math.huge or value == -math.huge) then
			warn("[BridgeServer] ignoring non-finite setting " .. name)
			return
		end
		target[field] = value
	else
		warn(("[BridgeServer] setting %s has type %s, expected %s"):format(name, type(value), type(current)))
	end
end

function ConfigLoader.load(): any
	local config = deepCopy(Defaults)
	local settings = ServerScriptService:FindFirstChild(config.SettingsName)
	if settings then
		for name, value in pairs(settings:GetAttributes()) do
			apply(config, name, value)
		end
		settings.AttributeChanged:Connect(function(name)
			apply(config, name, settings:GetAttribute(name))
		end)
	end
	return config
end

return ConfigLoader
