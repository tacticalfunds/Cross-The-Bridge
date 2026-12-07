--!strict
-- Drives the RoundMachine each frame and fans its events out to services.
-- Map attributes (HUD contract): Phase, TimeLeft, Round, SpectatorPosition
-- (+ new, optional: Waiting, LastEndReason, LastEscaped, LastRunners, RoundEndsAt).

local Players = game:GetService("Players")

local Rounds = {}
Rounds.__index = Rounds

local END_TEXT = {
	TimeUp = "Time's up! The bridge held them back.",
	AllEscaped = "Every runner crossed the bridge!",
	AllEliminated = "The cannons won - no runner made it across.",
	RunnersDone = "Round over - every runner crossed or fell.",
	NoRunners = "No runners left - round over.",
	NoPlayers = "Round cancelled.",
	Reset = "Round reset.",
}

function Rounds.new(ctx: any)
	local self = setmetatable({}, Rounds)
	self.ctx = ctx
	self.lastShown = -1
	return self
end

function Rounds:_context()
	local total, active, escaped = self.ctx.session:counts()
	return {
		playerCount = #Players:GetPlayers(),
		runnersTotal = total,
		runnersActive = active,
		runnersEscaped = escaped,
	}
end

function Rounds:_publish(force: boolean?)
	local ctx = self.ctx
	local map = ctx.world.map
	local m = ctx.machine
	local shown = m:displayTime()
	if force or shown ~= self.lastShown then
		self.lastShown = shown
		map:SetAttribute("TimeLeft", shown)
	end
	if force then
		map:SetAttribute("Phase", m.phase)
		map:SetAttribute("Round", m.round)
		map:SetAttribute("RoundEndsAt", ctx.now() + m.timeLeft)
		local sp = ctx.world:spectatorPosition()
		if sp then
			map:SetAttribute("SpectatorPosition", sp)
		end
	end
	if map:GetAttribute("Waiting") ~= m.waiting then
		map:SetAttribute("Waiting", m.waiting)
	end
end

function Rounds:_handle(ev: any, now: number)
	local ctx = self.ctx
	local s = ctx.services
	if ev.kind == "RoundStarted" then
		s.Projectiles:cancelAll()
		s.Abilities:cleanup()
		ctx.scheduler:cancelAll()
		ctx.physics:Reset()
		s.BridgeDamage:restoreAll()
		s.Cannons:onRoundStart()
		s.PlayerRoster:onRoundStart(ev.round)
	elseif ev.kind == "BattleStarted" then
		s.Cannons:onBattleStart(now)
		ctx.remote:noticeAll("Battle! The cannons open fire.")
	elseif ev.kind == "RoundEnded" then
		local total, _, escaped = ctx.session:counts()
		ctx.world.map:SetAttribute("LastEndReason", ev.reason or "Reset")
		ctx.world.map:SetAttribute("LastEscaped", escaped)
		ctx.world.map:SetAttribute("LastRunners", total)
		s.Projectiles:cancelAll()
		s.Abilities:cleanup()
		ctx.scheduler:cancelAll()
		s.Cannons:onRoundEnd()
		s.PlayerRoster:onRoundEnd()
		ctx.remote:noticeAll(END_TEXT[ev.reason or ""] or "Round over.")
	end
	self:_publish(true)
end

function Rounds:step(dt: number, now: number)
	local ctx = self.ctx
	for _, ev in ipairs(ctx.machine:step(dt, self:_context())) do
		self:_handle(ev, now)
	end
	ctx.scheduler:pump(now, ctx.machine.generation)
	self:_publish(false)
end

-- Solo-only reset (ResetButton). Safe to call repeatedly.
function Rounds:requestReset(player: Player)
	local ctx = self.ctx
	if #Players:GetPlayers() > 1 then
		ctx.remote:notice(player, "Reset is only available on a solo server.")
		return
	end
	local events = ctx.machine:forceReset("Reset")
	for _, ev in ipairs(events) do
		self:_handle(ev, ctx.now())
	end
	ctx.services.Projectiles:cancelAll()
	ctx.physics:Reset()
	ctx.services.BridgeDamage:restoreAll()
	self:_publish(true)
end

function Rounds:hookResetButton()
	local button = self.ctx.world.resetButton
	if not button then
		return
	end
	for _, d in ipairs(button:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			d.Triggered:Connect(function(p)
				self:requestReset(p)
			end)
		elseif d:IsA("ClickDetector") then
			d.MouseClick:Connect(function(p)
				self:requestReset(p)
			end)
		end
	end
end

return Rounds
