--!strict
-- Compatibility adapter for the tested ServerScriptService.BridgePhysics
-- module. This file does NOT implement bridge destruction: it forwards to the
-- existing contract and isolates errors so a physics fault can't stop rounds.
--
-- Contract (preserved):
--   Init(bridge)  Blast(position, radius, strength)  Reset()  GetStatus()
--   RepairNearest(position, maxDistance) -> { success, reason?, segmentName?, healthPercent? }
--
-- If BridgePhysics is not a ModuleScript (e.g. still a Script), the adapter
-- runs in DEGRADED mode: blasts/repairs are logged and no geometry changes.

local ServerScriptService = game:GetService("ServerScriptService")

local PhysicsAdapter = {}
PhysicsAdapter.__index = PhysicsAdapter

function PhysicsAdapter.new(config: any, bridge: Instance)
	local self = setmetatable({}, PhysicsAdapter)
	self.degraded = true
	self.initialized = false
	self.impl = nil :: any
	local mod = ServerScriptService:FindFirstChild(config.PhysicsModuleName)
	if mod and mod:IsA("ModuleScript") then
		local ok, impl = pcall(require, mod)
		if ok and type(impl) == "table" and type(impl.Blast) == "function" and type(impl.Reset) == "function" then
			self.impl = impl
			self.degraded = false
		else
			warn("[BridgeServer] BridgePhysics failed to load or lacks the contract: " .. tostring(impl))
		end
	else
		warn(
			"[BridgeServer] ServerScriptService."
				.. config.PhysicsModuleName
				.. " is not a ModuleScript; running in DEGRADED mode (no destruction). See docs/INTEGRATION.md."
		)
	end
	if self.impl and type(self.impl.Init) == "function" then
		local ok, err = pcall(self.impl.Init, bridge)
		if ok then
			self.initialized = true
		else
			warn("[BridgeServer] BridgePhysics.Init failed: " .. tostring(err))
		end
	end
	return self
end

function PhysicsAdapter:_call(name: string, ...: any): (boolean, any)
	local impl = self.impl
	if not impl or type(impl[name]) ~= "function" then
		return false, "Unavailable"
	end
	local ok, result = pcall(impl[name], ...)
	if not ok then
		warn(("[BridgeServer] BridgePhysics.%s error: %s"):format(name, tostring(result)))
	end
	return ok, result
end

function PhysicsAdapter:Blast(position: Vector3, radius: number, strength: number?)
	self:_call("Blast", position, radius, strength)
end

function PhysicsAdapter:Reset()
	self:_call("Reset")
end

function PhysicsAdapter:GetStatus(): any
	local ok, status = self:_call("GetStatus")
	return if ok then status else nil
end

-- Always returns a well-formed RepairResult.
function PhysicsAdapter:RepairNearest(position: Vector3, maxDistance: number): any
	local ok, result = self:_call("RepairNearest", position, maxDistance)
	if not ok then
		return { success = false, reason = if self.degraded then "PhysicsUnavailable" else "PhysicsError" }
	end
	if type(result) ~= "table" then
		return { success = false, reason = "BadResult" }
	end
	return {
		success = result.success == true,
		reason = if type(result.reason) == "string" then result.reason else nil,
		segmentName = if type(result.segmentName) == "string" then result.segmentName else nil,
		healthPercent = if type(result.healthPercent) == "number" then result.healthPercent else nil,
	}
end

return PhysicsAdapter
