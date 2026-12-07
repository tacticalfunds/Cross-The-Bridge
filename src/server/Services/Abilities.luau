--!strict
-- Runner abilities: one Repair (within RepairRange), one Sprint
-- (WalkSpeed 16 -> 25 for 4 s), one Smoke cloud (8 s). Server-validated:
-- active runner, Battle phase, items left, alive character, ability cooldown.
-- Repair is only consumed if BridgePhysics.RepairNearest succeeds.
-- Delayed effects are generation-guarded; round end restores everything.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local Core = ReplicatedStorage:WaitForChild("BridgeCore")
local RateLimiter = require(Core:WaitForChild("RateLimiter"))

local Abilities = {}
Abilities.__index = Abilities

local REASONS = {
	NotBattle = "Abilities unlock when the battle starts.",
	NotRunner = "Only active runners can use that.",
	NoneLeft = "None left this round.",
	NotInGame = "You're not in the round yet.",
}

function Abilities.new(ctx: any)
	local self = setmetatable({}, Abilities)
	self.ctx = ctx
	self.cooldown = RateLimiter.Cooldown.new()
	self.smokes = {} :: { { pos: Vector3, untilTime: number, part: BasePart } }
	return self
end

local function aliveRoot(player: Player): (BasePart?, Humanoid?)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then
		return root, hum
	end
	return nil, nil
end

function Abilities:_gate(player: Player, item: string): (boolean, BasePart?, Humanoid?)
	local ctx = self.ctx
	local id = tostring(player.UserId)
	local ok, reason = ctx.session:canUse(id, item, ctx.machine.phase)
	if not ok then
		ctx.remote:notice(player, REASONS[reason or ""] or "Can't do that now.")
		return false
	end
	local root, hum = aliveRoot(player)
	if not root then
		return false
	end
	if not self.cooldown:try(id, ctx.now(), ctx.config.AbilityCooldown) then
		return false
	end
	return true, root, hum
end

function Abilities:repair(player: Player)
	local ok, root = self:_gate(player, "Repairs")
	if not ok or not root then
		return
	end
	local ctx = self.ctx
	local result = ctx.physics:RepairNearest(root.Position, ctx.config.RepairRange)
	if result.success then
		ctx.services.BridgeDamage:restoreSegment(result.segmentName)
		ctx.session:consume(tostring(player.UserId), "Repairs")
		ctx.services.Players:publish(player)
		ctx.remote:notice(
			player,
			("Repaired %s%s"):format(
				result.segmentName or "section",
				if result.healthPercent then (" (%d%%)"):format(math.floor(result.healthPercent + 0.5)) else ""
			)
		)
	else
		ctx.remote:notice(player, "Nothing to repair within " .. ctx.config.RepairRange .. " studs" .. (if result.reason then " (" .. result.reason .. ")" else ""))
	end
end

function Abilities:sprint(player: Player)
	local ok, _, hum = self:_gate(player, "Sprints")
	if not ok or not hum then
		return
	end
	local ctx = self.ctx
	local id = tostring(player.UserId)
	ctx.session:consume(id, "Sprints")
	local untilTime = ctx.now() + ctx.config.SprintDuration
	local dazed = player:GetAttribute("ConcussedUntil")
	if not (type(dazed) == "number" and ctx.now() < dazed) then
		hum.WalkSpeed = ctx.config.SprintWalkSpeed -- if dazed, the daze restore applies sprint speed
	end
	player:SetAttribute("SprintUntil", untilTime)
	ctx.services.Players:publish(player)
	ctx.scheduler:schedule(untilTime, ctx.machine.generation, function()
		if hum.Parent and hum.WalkSpeed == ctx.config.SprintWalkSpeed then
			hum.WalkSpeed = ctx.config.RunnerWalkSpeed
		end
		player:SetAttribute("SprintUntil", nil)
	end, "sprint:" .. id)
end

function Abilities:smoke(player: Player)
	local ok, root = self:_gate(player, "Smokes")
	if not ok or not root then
		return
	end
	local ctx = self.ctx
	ctx.session:consume(tostring(player.UserId), "Smokes")
	ctx.services.Players:publish(player)
	local cloud = Instance.new("Part")
	cloud.Name = "SmokeCloud"
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.CanQuery = false
	cloud.CanTouch = false
	cloud.Transparency = 1
	cloud.Size = Vector3.new(1, 1, 1)
	cloud.Position = root.Position
	local emitter = Instance.new("Smoke")
	emitter.Size = ctx.config.SmokeRadius
	emitter.RiseVelocity = 2
	emitter.Opacity = 0.6
	emitter.Color = Color3.fromRGB(200, 200, 195)
	emitter.Parent = cloud
	cloud.Parent = ctx.services.Projectiles.folder
	Debris:AddItem(cloud, ctx.config.SmokeDuration + 1)
	table.insert(self.smokes, { pos = root.Position, untilTime = ctx.now() + ctx.config.SmokeDuration, part = cloud })
end

-- Smoke hides runners from automatic pressure targeting and widens scatter.
function Abilities:isSmoked(pos: Vector3): boolean
	local now = self.ctx.now()
	local r = self.ctx.config.SmokeRadius
	for _, s in ipairs(self.smokes) do
		if now < s.untilTime and (s.pos - pos).Magnitude <= r then
			return true
		end
	end
	return false
end

function Abilities:step(now: number)
	if #self.smokes == 0 then
		return
	end
	local keep = {}
	for _, s in ipairs(self.smokes) do
		if now < s.untilTime then
			table.insert(keep, s)
		else
			s.part:Destroy()
		end
	end
	self.smokes = keep
end

-- Round end/reset: clear clouds, restore speeds. Idempotent.
function Abilities:cleanup()
	for _, s in ipairs(self.smokes) do
		s.part:Destroy()
	end
	self.smokes = {}
	self.cooldown:clear()
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute("SprintUntil", nil)
		player:SetAttribute("ConcussedUntil", nil)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.WalkSpeed = self.ctx.config.RunnerWalkSpeed
		end
	end
end

return Abilities
