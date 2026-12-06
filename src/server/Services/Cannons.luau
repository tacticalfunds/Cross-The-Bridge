--!strict
-- Automatic cannons. During Battle every cannon fires on its own schedule
-- (default every 3 s, 16 shells, 8 s restock) whether or not anyone is
-- mounted. A mounted Attacker only steers: a fresh, validated Aim replaces the
-- automatic target choice. Fire requests never add shots.
-- Cannon attributes kept for the HUD: Ammo, ReloadUntil (server time), ShotsFired,
-- plus new: Occupant (UserId or 0), NextShotAt (server time), AutoTarget (string).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Core = ReplicatedStorage:WaitForChild("BridgeCore")
local CannonState = require(Core:WaitForChild("CannonState"))
local Targeting = require(Core:WaitForChild("Targeting"))
local Validation = require(Core:WaitForChild("Validation"))
local Ballistics = require(Core:WaitForChild("Ballistics"))

local Cannons = {}
Cannons.__index = Cannons

function Cannons.new(ctx: any)
	local self = setmetatable({}, Cannons)
	self.ctx = ctx
	self.states = {} :: { [number]: any }
	self.lastTargeted = {} :: { [string]: number }
	self.routeShots = {} :: { [string]: number }
	self.rng = Random.new()
	self.mountedAt = {} :: { [string]: number }
	for i, model in pairs(ctx.world.cannons) do
		self.states[i] = CannonState.new(i, ctx.config)
		self:_publish(i)
		self:_hookPrompts(i, model)
	end
	return self
end

function Cannons:_publish(i: number)
	local model = self.ctx.world.cannons[i]
	local st = self.states[i]
	if not model or not st then
		return
	end
	model:SetAttribute("Ammo", st.ammo)
	model:SetAttribute("ReloadUntil", st.reloadUntil)
	model:SetAttribute("ShotsFired", st.shotsFired)
	model:SetAttribute("NextShotAt", if st.nextFireAt == math.huge then 0 else st.nextFireAt)
	model:SetAttribute("MaxAmmo", self.ctx.config.Shells)
	model:SetAttribute("FireInterval", st.interval)
	model:SetAttribute("RestockTime", self.ctx.config.RestockTime)
	model:SetAttribute("AutoFire", self.ctx.config.AutoFire)
	local occupant = self.ctx.session:cannonOccupant(i)
	model:SetAttribute("Occupant", if occupant then tonumber(occupant) else 0)
end

-- Existing gameplay ProximityPrompts inside each cannon model mount it.
function Cannons:_hookPrompts(i: number, model: Instance)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			d.Triggered:Connect(function(player)
				self:requestMount(player, i)
			end)
		end
	end
	local pad = model:FindFirstChild("ReturnPad")
	if pad and pad:IsA("BasePart") then
		pad.Touched:Connect(function(hit)
			local player = Players:GetPlayerFromCharacter(hit.Parent)
			if player and self.ctx.session:get(tostring(player.UserId)) then
				local rec = self.ctx.session:get(tostring(player.UserId))
				local since = self.mountedAt[tostring(player.UserId)] or -math.huge
				if rec and rec.cannon == i and self.ctx.now() - since > 2 then
					self.ctx.services.Players:leaveCannon(player)
				end
			end
		end)
	end
end

function Cannons:requestMount(player: Player, i: number)
	local ctx = self.ctx
	local id = tostring(player.UserId)
	local rec = ctx.session:get(id)
	if not rec or rec.role ~= "Attacker" then
		ctx.remote:notice(player, "Only this round's attackers can man a cannon.")
		return
	end
	local occupant = ctx.session:cannonOccupant(i)
	if occupant and occupant ~= id then
		ctx.remote:notice(player, "That cannon is already manned.")
		return
	end
	ctx.session:setCannon(id, i)
	self.mountedAt[id] = ctx.now()
	ctx.services.Players:placeAtCannon(player, i)
	self:_publish(i)
	ctx.remote:mounted(player, i)
	player:SetAttribute("Cannon", i)
end

function Cannons:freeCannon(i: number?)
	if i and self.states[i] then
		self.states[i]:clearAim()
		self:_publish(i)
	end
end

function Cannons:handleAim(player: Player, target: any)
	local ctx = self.ctx
	if typeof(target) ~= "Vector3" then
		return
	end
	local rec = ctx.session:get(tostring(player.UserId))
	if not rec or rec.role ~= "Attacker" or not rec.cannon then
		return
	end
	local st = self.states[rec.cannon]
	local origin = ctx.world:cannonOrigin(rec.cannon)
	if not st or not origin then
		return
	end
	local ok = Validation.validateAim(
		target,
		origin,
		ctx.config.MaxCannonRange,
		ctx.world.aimBounds,
		ctx.config.AimBoundsPadding,
		ctx.config.MaxCoordinate
	)
	if ok then
		st:setAim(target, ctx.now())
	end
end

function Cannons:onRoundStart()
	table.clear(self.lastTargeted)
	table.clear(self.routeShots)
	for i, st in pairs(self.states) do
		st:resetRound()
		self:_publish(i)
	end
end

function Cannons:onBattleStart(now: number)
	for i, st in pairs(self.states) do
		st:onBattleStart(now)
		self:_publish(i)
	end
end

function Cannons:onRoundEnd()
	for i, st in pairs(self.states) do
		st:resetRound()
		self:_publish(i)
	end
end

function Cannons:_runnerSnapshot(): { { pos: Vector3, smoked: boolean } }
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if self.ctx.session:isActiveRunner(tostring(player.UserId)) then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				table.insert(list, {
					pos = root.Position,
					smoked = self.ctx.services.Abilities:isSmoked(root.Position),
				})
			end
		end
	end
	return list
end

function Cannons:step(now: number)
	local ctx = self.ctx
	local phase = ctx.machine.phase
	local progress = ctx.machine:battleProgress()
	local interval = Ballistics.fireInterval(progress, ctx.config.FireInterval, ctx.config.FireIntervalLate)
	local runners = nil
	local candidates = nil
	for i, st in pairs(self.states) do
		if st:update(now) then
			self:_publish(i)
		end
		st:setInterval(interval)
		if not st:canFire(now, phase) then
			continue
		end
		local origin = ctx.world:cannonOrigin(i)
		if not origin then
			continue
		end
		local target: Vector3? = nil
		local targetName: string? = nil
		local scatter = Ballistics.scatterRadius(progress, ctx.config.ScatterStart, ctx.config.ScatterEnd)
		local aim = st:currentAim(now)
		if aim and ctx.session:cannonOccupant(i) then
			target = aim
			scatter = ctx.config.MountedScatter
		else
			runners = runners or self:_runnerSnapshot()
			candidates = candidates or ctx.world:candidates()
			local pick = Targeting.choose({
				cannonPos = origin,
				maxRange = ctx.config.MaxCannonRange,
				candidates = candidates,
				runners = runners,
				inFlight = ctx.services.Projectiles:inFlight(),
				lastTargeted = self.lastTargeted,
				routeShots = self.routeShots,
				now = now,
				weights = ctx.config.Targeting,
				rng = function()
					return self.rng:NextNumber()
				end,
			})
			if pick then
				target, targetName = pick.aim, pick.name
				self.lastTargeted[pick.name] = now
				self.routeShots[pick.route] = (self.routeShots[pick.route] or 0) + 1
			end
		end
		if not target then
			-- nothing left to shoot: hold fire without spending ammo
			st.nextFireAt = now + 1
			continue
		end
		if ctx.services.Abilities:isSmoked(target) then
			scatter *= ctx.config.SmokeScatterMultiplier
		end
		local dx, dz = Ballistics.scatter(scatter, self.rng:NextNumber(), self.rng:NextNumber())
		local landing = target + Vector3.new(dx, 0, dz)
		st:fire(now)
		ctx.services.Projectiles:launch(i, origin, landing, targetName)
		local model = ctx.world.cannons[i]
		model:SetAttribute("AutoTarget", targetName or "Manual")
		self:_publish(i)
	end
end

return Cannons
