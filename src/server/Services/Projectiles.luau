--!strict
-- Server-authoritative shells. One Heartbeat steps every shell (no per-shell
-- threads). Each shell carries the round generation it was fired in; if the
-- round ends or resets before it lands, it is removed without effect.
-- Visual parts are anchored and have CanCollide/CanQuery/CanTouch off so they
-- never interact with the many stud parts or with raycasts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local Core = ReplicatedStorage:WaitForChild("BridgeCore")
local Ballistics = require(Core:WaitForChild("Ballistics"))
local FXMath = require(Core:WaitForChild("FXMath"))

local Projectiles = {}
Projectiles.__index = Projectiles

type Shell = {
	origin: Vector3,
	target: Vector3,
	targetName: string?,
	cannon: number,
	launchedAt: number,
	flight: number,
	generation: number,
	part: BasePart,
	marker: BasePart,
}

local function inert(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

function Projectiles.new(ctx: any)
	local self = setmetatable({}, Projectiles)
	self.ctx = ctx
	self.shells = {} :: { Shell }
	local folder = Workspace:FindFirstChild("BridgeRuntime") or Instance.new("Folder")
	folder.Name = "BridgeRuntime"
	folder.Parent = Workspace
	self.folder = folder
	return self
end

function Projectiles:launch(cannon: number, origin: Vector3, target: Vector3, targetName: string?)
	local cfg = self.ctx.config
	local flight =
		Ballistics.flightTime((target - origin).Magnitude, cfg.ShellSpeed, cfg.MinFlightTime, cfg.MaxFlightTime)

	local part = Instance.new("Part")
	part.Name = "Shell"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(2.2, 2.2, 2.2)
	part.Material = Enum.Material.Metal
	part.Color = Color3.fromRGB(35, 35, 38)
	inert(part)
	part.CFrame = CFrame.new(origin)
	part.Parent = self.folder

	-- Landing telegraph: visible for the whole flight (>= MinFlightTime).
	local marker = Instance.new("Part")
	marker.Name = "ShellTelegraph"
	marker.Shape = Enum.PartType.Cylinder
	marker.Size = Vector3.new(0.3, cfg.RunnerDamageRadius * 2, cfg.RunnerDamageRadius * 2)
	marker.Material = Enum.Material.Neon
	marker.Color = Color3.fromRGB(255, 170, 40)
	marker.Transparency = 0.55
	inert(marker)
	marker.CFrame = CFrame.new(target + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90))
	marker:SetAttribute("LandsAt", self.ctx.now() + flight)
	marker:SetAttribute("Cannon", cannon)
	marker.Parent = self.folder

	table.insert(self.shells, {
		origin = origin,
		target = target,
		targetName = targetName,
		cannon = cannon,
		launchedAt = self.ctx.now(),
		flight = flight,
		generation = self.ctx.machine.generation,
		part = part,
		marker = marker,
	})
end

-- For Targeting: shells still in the air.
function Projectiles:inFlight(): { { name: string, pos: Vector3 } }
	local list = {}
	for _, s in ipairs(self.shells) do
		table.insert(list, { name = s.targetName or "", pos = s.target })
	end
	return list
end

local function destroyShell(s: Shell)
	s.part:Destroy()
	s.marker:Destroy()
end

function Projectiles:step(now: number)
	local cfg = self.ctx.config
	local gen = self.ctx.machine.generation
	local keep = {}
	local landed = {}
	for _, s in ipairs(self.shells) do
		if s.generation ~= gen then
			destroyShell(s) -- round changed: cancel silently
		else
			local t = (now - s.launchedAt) / s.flight
			if t >= 1 then
				table.insert(landed, s)
			else
				local x, y, z = Ballistics.arcPoint(s.origin, s.target, t, cfg.ArcHeight)
				s.part.CFrame = CFrame.new(x, y, z)
				s.marker.Transparency = 0.55 - 0.35 * t
				table.insert(keep, s)
			end
		end
	end
	self.shells = keep
	for _, s in ipairs(landed) do
		destroyShell(s)
		self:_impact(s.target)
	end
end

function Projectiles:_impact(pos: Vector3)
	local cfg = self.ctx.config
	-- Cosmetic effect is drawn by each client (ImpactFX). No Explosion instance:
	-- nothing here can apply pressure or break joints; BridgePhysics owns damage.
	self.ctx.physics:Blast(pos, cfg.BlastRadius, cfg.BlastStrength)
	-- visible dents/holes after the physics has applied this hit's health damage
	local ok, color, material = pcall(self.ctx.services.BridgeDamage.onImpact, self.ctx.services.BridgeDamage, pos)
	if not ok then
		warn("[BridgeServer] BridgeDamage.onImpact failed: " .. tostring(color))
		color, material = nil, nil
	end
	self.ctx.remote.event:FireAllClients("Impact", pos, cfg.BlastRadius, color, material)
	self:_damageRunners(pos)
end

-- True if solid, non-decorative geometry blocks the line from blast to target.
function Projectiles:_covered(from: Vector3, to: Vector3, exclude: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local list = table.clone(exclude)
	table.insert(list, self.folder)
	for _ = 1, 4 do
		params.FilterDescendantsInstances = list
		local hit = Workspace:Raycast(from, to - from, params)
		if not hit then
			return false
		end
		local inst = hit.Instance
		if inst:GetAttribute("DecorativeStud") == true or not inst.CanCollide or inst.Transparency >= 0.9 then
			table.insert(list, inst) -- studs and see-through parts aren't cover
		else
			return true
		end
	end
	return false
end

function Projectiles:_damageRunners(pos: Vector3)
	local cfg = self.ctx.config
	local chars = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(chars, p.Character)
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if not self.ctx.session:isActiveRunner(tostring(player.UserId)) then
			continue
		end
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then
			continue
		end
		local d = (root.Position - pos).Magnitude
		local dmg = Ballistics.runnerDamage(d, cfg.RunnerDamageRadius, cfg.RunnerMaxDamage, cfg.RunnerMinDamage)
		if dmg <= 0 then
			continue
		end
		if self:_covered(pos + Vector3.new(0, 2, 0), root.Position, chars) then
			dmg = math.floor(dmg * cfg.CoverDamageMultiplier + 0.5)
		end
		hum:TakeDamage(dmg)
		local away = root.Position - pos
		local flat = Vector3.new(away.X, 0, away.Z)
		if flat.Magnitude > 0.1 and cfg.KnockbackSpeed > 0 then
			-- Characters are network-owned by their client, so the client applies the push.
			local falloff = 1 - math.clamp(d / cfg.RunnerDamageRadius, 0, 1) * 0.5
			local speed = cfg.KnockbackSpeed * falloff
			local push = flat.Unit * speed + Vector3.new(0, speed * cfg.KnockbackLift, 0)
			self.ctx.remote.event:FireClient(player, "Knockback", push)
		end
		if d < cfg.ConcussionRadius and hum.Health > 0 then
			self:_daze(player, hum)
		end
	end
end

-- Concussion: brief slow-down. Restores to sprint speed if a sprint is still
-- running, else run speed. Generation-guarded; round cleanup resets speeds anyway.
function Projectiles:_daze(player: Player, hum: Humanoid)
	local ctx = self.ctx
	local cfg = ctx.config
	local now = ctx.now()
	local untilTime = now + cfg.ConcussionDuration
	local prev = player:GetAttribute("ConcussedUntil")
	player:SetAttribute("ConcussedUntil", if type(prev) == "number" then math.max(prev, untilTime) else untilTime)
	hum.WalkSpeed = cfg.ConcussedWalkSpeed
	ctx.scheduler:schedule(untilTime, ctx.machine.generation, function()
		local current = player:GetAttribute("ConcussedUntil")
		if type(current) == "number" and ctx.now() < current - 0.01 then
			return -- a later blast extended the daze; its own job restores
		end
		player:SetAttribute("ConcussedUntil", nil)
		if hum.Parent and hum.Health > 0 then
			hum.WalkSpeed = FXMath.restoreSpeed(ctx.now(), player:GetAttribute("SprintUntil"), cfg.RunnerWalkSpeed, cfg.SprintWalkSpeed)
		end
	end, "daze:" .. player.UserId)
end

-- Remove every shell (round end / reset). Idempotent.
function Projectiles:cancelAll()
	for _, s in ipairs(self.shells) do
		destroyShell(s)
	end
	self.shells = {}
end

return Projectiles
