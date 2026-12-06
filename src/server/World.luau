--!strict
-- Adapter over the existing Workspace.StudBridgeMap. Reads only; never
-- rebuilds geometry. Missing optional pieces produce warnings, not errors.

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Targeting = require(ReplicatedStorage:WaitForChild("BridgeCore"):WaitForChild("Targeting"))

local World = {}
World.__index = World

local function boxOf(inst: Instance?): (CFrame?, Vector3?)
	if not inst then
		return nil, nil
	end
	if inst:IsA("BasePart") then
		return inst.CFrame, inst.Size
	elseif inst:IsA("Model") then
		local cf, size = inst:GetBoundingBox()
		return cf, size
	end
	return nil, nil
end

function World.positionOf(inst: Instance?): Vector3?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("PVInstance") then
		return (inst :: any):GetPivot().Position
	end
	return nil
end

local function insideBox(cf: CFrame, size: Vector3, pos: Vector3, pad: number): boolean
	local p = cf:PointToObjectSpace(pos)
	local h = size / 2
	return math.abs(p.X) <= h.X + pad and math.abs(p.Y) <= h.Y + pad and math.abs(p.Z) <= h.Z + pad
end

function World.load(config: any)
	local self = setmetatable({}, World)
	self.config = config
	local map = Workspace:WaitForChild(config.MapName, 30)
	assert(map, "[BridgeServer] Workspace." .. config.MapName .. " not found")
	self.map = map
	self.bridge = map:FindFirstChild("Bridge")
	assert(self.bridge, "[BridgeServer] " .. config.MapName .. ".Bridge not found")

	self.cannons = {} :: { Model }
	local cannons = map:FindFirstChild("Cannons")
	if cannons then
		for i = 1, 3 do
			local c = cannons:FindFirstChild("Cannon" .. i)
			if c then
				self.cannons[i] = c
			else
				warn("[BridgeServer] missing Cannons.Cannon" .. i)
			end
		end
	end

	self.segments = {} :: { Model }
	self.mainCount = 0
	for _, child in ipairs(self.bridge:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute("BridgeSegment") == true then
			table.insert(self.segments, child)
			if string.find(child.Name, "^Segment%d+$") then
				self.mainCount += 1
			end
		end
	end
	if #self.segments == 0 then
		warn("[BridgeServer] no BridgeSegment models found under Bridge")
	end

	local bcf, bsize = self.bridge:GetBoundingBox()
	self.bridgeCFrame, self.bridgeSize = bcf, bsize
	local half = bsize / 2
	-- axis-aligned bounds for aim validation (conservative: uses all 8 corners)
	local minV, maxV = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local p = bcf:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
				minV, maxV = minV:Min(p), maxV:Max(p)
			end
		end
	end
	self.aimBounds = { minX = minV.X, minY = minV.Y, minZ = minV.Z, maxX = maxV.X, maxY = maxV.Y, maxZ = maxV.Z }

	self.finish = map:FindFirstChild("Finish")
	self.spawn = map:FindFirstChild("SpawnLocation")
	self.resetButton = map:FindFirstChild("ResetButton")
	local landscape = map:FindFirstChild("Landscape")
	local river = landscape and landscape:FindFirstChild("River")
	local rcf, rsize = boxOf(river)
	self.riverTopY = if rcf and rsize then rcf.Position.Y + rsize.Y / 2 else nil
	if not self.riverTopY then
		warn("[BridgeServer] Landscape.River not found; only KillY eliminates")
	end
	if not self.finish then
		warn("[BridgeServer] Finish not found; crossings cannot be awarded")
	end
	return self
end

function World:spectatorPosition(): Vector3?
	local p = self.map:GetAttribute("SpectatorPosition")
	if typeof(p) == "Vector3" then
		return p
	end
	return World.positionOf(self.map:FindFirstChild("GalleryPortal1"))
end

function World:spawnCFrame(): CFrame
	local spawn = self.spawn
	if spawn and spawn:IsA("BasePart") then
		local jitter = Vector3.new(math.random(-4, 4), 0, math.random(-4, 4))
		return CFrame.new(spawn.Position + Vector3.new(0, spawn.Size.Y / 2 + 3, 0) + jitter)
	end
	return CFrame.new(0, 50, 0)
end

function World:isInFinish(pos: Vector3): boolean
	local cf, size = boxOf(self.finish)
	return cf ~= nil and size ~= nil and insideBox(cf, size, pos, self.config.FinishPadding)
end

function World:isInRiver(pos: Vector3): boolean
	if pos.Y < self.config.KillY then
		return true
	end
	return self.riverTopY ~= nil and pos.Y < self.riverTopY + self.config.RiverMargin
end

function World:isOnBridge(pos: Vector3, pad: number): boolean
	return insideBox(self.bridgeCFrame, self.bridgeSize, pos, pad)
end

function World:cannonOrigin(index: number): Vector3?
	local c = self.cannons[index]
	if not c then
		return nil
	end
	return World.positionOf(c:FindFirstChild("Barrel")) or c:GetPivot().Position
end

-- Snapshot of segments for Targeting.
function World:candidates(): { any }
	local t = self.config.Targeting
	local list = {}
	for _, seg in ipairs(self.segments) do
		if seg.Parent ~= self.bridge then
			continue
		end
		local aim = seg:GetAttribute("AimPosition")
		if typeof(aim) ~= "Vector3" then
			aim = seg:GetPivot().Position
		end
		local health = seg:GetAttribute("Health")
		local maxHealth = seg:GetAttribute("MaxHealth")
		local pct = 1
		if type(health) == "number" and type(maxHealth) == "number" and maxHealth > 0 then
			pct = health / maxHealth
		end
		local route = seg:GetAttribute("Route")
		table.insert(list, {
			name = seg.Name,
			aim = aim,
			route = if type(route) == "string" then route else Targeting.routeForName(seg.Name),
			index = Targeting.indexForName(seg.Name),
			healthPct = pct,
			destroyed = seg:GetAttribute("Destroyed") == true,
			pending = seg:GetAttribute("CollapsePending") == true,
			safe = seg:GetAttribute("SafeFromAuto") == true
				or Targeting.isSafe(seg.Name, self.mainCount, t.SafeStartSections, t.SafeEndSections),
		})
	end
	return list
end

return World
