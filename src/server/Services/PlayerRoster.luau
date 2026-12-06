--!strict
-- Joining/leaving, character placement, HUD attributes, finish/river
-- monitoring, eliminations, crossing rewards and spectator isolation.
-- Player attributes (HUD contract): Role, Cannon, Repairs, Sprints, Smokes, Escaped
-- (+ new, optional: Eliminated, SprintUntil).

local Players = game:GetService("Players")

local PlayerRoster = {}
PlayerRoster.__index = PlayerRoster

function PlayerRoster.new(ctx: any)
	local self = setmetatable({}, PlayerRoster)
	self.ctx = ctx
	self.lastMonitor = 0
	self.connections = {} :: { [Player]: { RBXScriptConnection } }
	return self
end

function PlayerRoster:start()
	Players.PlayerAdded:Connect(function(p)
		self:_onJoin(p)
	end)
	Players.PlayerRemoving:Connect(function(p)
		self:_onLeave(p)
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(self._onJoin, self, p)
	end
end

local function idOf(player: Player): string
	return tostring(player.UserId)
end

function PlayerRoster:_onJoin(player: Player)
	local ctx = self.ctx
	if ctx.session:get(idOf(player)) then
		return
	end
	local stats = player:FindFirstChild("leaderstats") or Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player
	if not stats:FindFirstChild("Crossings") then
		local v = Instance.new("IntValue")
		v.Name = "Crossings"
		v.Parent = stats
	end
	ctx.session:join(idOf(player), ctx.machine.phase)
	self:publish(player)
	local conns = {}
	table.insert(conns, player.CharacterAdded:Connect(function(char)
		self:_onCharacter(player, char)
	end))
	self.connections[player] = conns
	if player.Character then
		self:_onCharacter(player, player.Character)
	end
	if ctx.machine.phase == "Battle" then
		ctx.remote:notice(player, "Battle in progress - watch from the gallery. You'll join next round.")
	end
end

function PlayerRoster:_onLeave(player: Player)
	local ctx = self.ctx
	local rec = ctx.session:leave(idOf(player))
	if rec and rec.cannon then
		ctx.services.Cannons:freeCannon(rec.cannon) -- keeps firing automatically
	end
	ctx.scheduler:cancelTag("sprint:" .. idOf(player))
	ctx.scheduler:cancelTag("daze:" .. idOf(player))
	ctx.remote:forget(player)
	for _, c in ipairs(self.connections[player] or {}) do
		c:Disconnect()
	end
	self.connections[player] = nil
end

function PlayerRoster:_onCharacter(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid", 10) :: Humanoid?
	if not hum then
		return
	end
	hum.WalkSpeed = self.ctx.config.RunnerWalkSpeed
	hum.Died:Connect(function()
		self:_onDied(player)
	end)
	task.defer(function()
		if player.Character == char then
			self:place(player)
		end
	end)
end

function PlayerRoster:_onDied(player: Player)
	local ctx = self.ctx
	if ctx.machine.phase ~= "Battle" then
		return
	end
	local outcome = ctx.session:markEliminated(idOf(player))
	if outcome == "Eliminated" then
		player:SetAttribute("Eliminated", true)
		self:publish(player)
		ctx.remote:notice(player, "You were knocked out. Respawning in the spectator gallery.")
	end
end

function PlayerRoster:publish(player: Player)
	local rec = self.ctx.session:get(idOf(player))
	if not rec then
		return
	end
	player:SetAttribute("Role", rec.role)
	player:SetAttribute("Cannon", rec.cannon)
	player:SetAttribute("Repairs", rec.inventory.Repairs or 0)
	player:SetAttribute("Sprints", rec.inventory.Sprints or 0)
	player:SetAttribute("Smokes", rec.inventory.Smokes or 0)
	player:SetAttribute("Escaped", rec.escaped)
	player:SetAttribute("Eliminated", rec.eliminated)
end

function PlayerRoster:publishAll()
	for _, p in ipairs(Players:GetPlayers()) do
		self:publish(p)
	end
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function PlayerRoster:_teleport(player: Player, cf: CFrame)
	local char = player.Character
	if char and char.PrimaryPart then
		char:PivotTo(cf)
		local root = rootOf(player)
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

function PlayerRoster:placeAtCannon(player: Player, i: number)
	local model = self.ctx.world.cannons[i]
	if not model then
		return
	end
	local pad = model:FindFirstChild("ReturnPad")
	local base = model:GetPivot()
	-- stand behind the barrel, facing it (ReturnPad stays reachable to leave)
	local origin = self.ctx.world:cannonOrigin(i) or base.Position
	local back = (base.Position - origin)
	local standPos = base.Position + (if back.Magnitude > 0.1 then back.Unit * 6 else Vector3.new(0, 0, 6)) + Vector3.new(0, 4, 0)
	if pad and pad:IsA("BasePart") and (pad.Position - standPos).Magnitude < 3 then
		standPos += Vector3.new(0, 0, 4)
	end
	self:_teleport(player, CFrame.lookAt(standPos, Vector3.new(origin.X, standPos.Y, origin.Z)))
end

function PlayerRoster:place(player: Player)
	local ctx = self.ctx
	local rec = ctx.session:get(idOf(player))
	if not rec then
		return
	end
	if rec.role == "Attacker" and rec.cannon then
		ctx.services.Cannons.mountedAt[idOf(player)] = ctx.now()
		self:placeAtCannon(player, rec.cannon)
	elseif rec.role == "Spectator" and ctx.machine.phase ~= "Intermission" then
		local pos = ctx.world:spectatorPosition()
		if pos then
			self:_teleport(player, CFrame.new(pos + Vector3.new(math.random(-3, 3), 3, math.random(-3, 3))))
		end
	else
		self:_teleport(player, ctx.world:spawnCFrame())
	end
end

function PlayerRoster:leaveCannon(player: Player)
	local ctx = self.ctx
	local idx = ctx.session:leaveCannon(idOf(player))
	if idx then
		ctx.services.Cannons:freeCannon(idx)
		ctx.remote:mounted(player, nil)
		self:publish(player)
		self:place(player)
		ctx.remote:notice(player, ("Left cannon %d - it keeps firing on its own."):format(idx))
	end
end

function PlayerRoster:practiceRunner(player: Player)
	local ctx = self.ctx
	local before = ctx.session:get(idOf(player))
	local idx = before and before.cannon
	local ok, reason = ctx.session:becomePractice(idOf(player))
	if not ok then
		ctx.remote:notice(player, if reason == "SoloOnly" then "Practice runs are for solo servers." else "Not available.")
		return
	end
	if idx then
		ctx.services.Cannons:freeCannon(idx)
		ctx.remote:mounted(player, nil)
	end
	player:SetAttribute("Eliminated", false)
	self:publish(player)
	self:_teleport(player, ctx.world:spawnCFrame())
	ctx.remote:notice(player, "Practice run: cross while the cannons fire automatically.")
end

-- New round: assign roles, refresh kits, position everyone.
function PlayerRoster:onRoundStart(round: number)
	local ctx = self.ctx
	local roles = ctx.session:assignRoles(round)
	for _, player in ipairs(Players:GetPlayers()) do
		local role = roles[idOf(player)]
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = hum.MaxHealth
			hum.WalkSpeed = ctx.config.RunnerWalkSpeed
		end
		self:publish(player)
		self:place(player)
		local rec = ctx.session:get(idOf(player))
		if role == "Attacker" and rec and rec.cannon then
			ctx.remote:mounted(player, rec.cannon)
			ctx.remote:notice(player, ("Round %d: you man cannon %d. It fires automatically - steer it to aim."):format(round, rec.cannon))
		elseif role == "Practice" then
			ctx.remote:notice(player, "Solo practice: cross the bridge while all three cannons fire.")
		elseif role == "Runner" then
			ctx.remote:notice(player, ("Round %d: cross the bridge to the fortress!"):format(round))
		end
	end
end

function PlayerRoster:onRoundEnd()
	local ctx = self.ctx
	for _, player in ipairs(Players:GetPlayers()) do
		local rec = ctx.session:get(idOf(player))
		if rec and rec.cannon then
			ctx.remote:mounted(player, nil)
		end
	end
	ctx.session:clearRound()
	for _, player in ipairs(Players:GetPlayers()) do
		self:publish(player)
		player:SetAttribute("Eliminated", false)
		self:place(player)
	end
end

function PlayerRoster:_escape(player: Player)
	local ctx = self.ctx
	if not ctx.session:markEscaped(idOf(player)) then
		return
	end
	local stats = player:FindFirstChild("leaderstats")
	local crossings = stats and stats:FindFirstChild("Crossings") :: IntValue?
	if crossings then
		crossings.Value += 1
	end
	self:publish(player)
	ctx.remote:noticeAll(player.DisplayName .. " crossed the bridge!")
end

function PlayerRoster:_fell(player: Player)
	local ctx = self.ctx
	local outcome = ctx.session:markEliminated(idOf(player))
	if outcome == "Respawn" then
		self:_teleport(player, ctx.world:spawnCFrame())
		ctx.remote:notice(player, "Into the river! Back to the lumber camp.")
	elseif outcome == "Eliminated" then
		self:publish(player)
		self:place(player)
		ctx.remote:notice(player, "Swept away by the river. Watching from the gallery.")
	end
end

-- 10 Hz: finish, river, spectator isolation.
function PlayerRoster:step(now: number)
	local ctx = self.ctx
	if now - self.lastMonitor < ctx.config.MonitorInterval then
		return
	end
	self.lastMonitor = now
	local phase = ctx.machine.phase
	for _, player in ipairs(Players:GetPlayers()) do
		local root = rootOf(player)
		if not root then
			continue
		end
		local id = idOf(player)
		local rec = ctx.session:get(id)
		if not rec then
			continue
		end
		local pos = root.Position
		if phase == "Battle" and ctx.session:isActiveRunner(id) then
			if ctx.world:isInFinish(pos) then
				self:_escape(player)
			elseif ctx.world:isInRiver(pos) then
				self:_fell(player)
			end
		elseif phase ~= "Intermission" and rec.role == "Spectator" then
			local gallery = ctx.world:spectatorPosition()
			local nearGallery = gallery ~= nil and (gallery - pos).Magnitude < 25
			if not nearGallery and (ctx.world:isOnBridge(pos, ctx.config.SpectatorBridgePadding) or ctx.world:isInRiver(pos)) then
				self:place(player) -- spectators can't stand on, load or block the bridge
			end
		elseif phase == "Preparation" and ctx.session:isActiveRunner(id) and ctx.world:isInRiver(pos) then
			self:_teleport(player, ctx.world:spawnCFrame())
		end
	end
end

return PlayerRoster
