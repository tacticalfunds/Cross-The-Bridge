--!strict
-- Round state machine: Intermission -> Preparation -> Battle -> Intermission.
-- Pure. The server calls step(dt, ctx) every frame and reacts to the events.
--
-- `generation` increases on every round start and every round end/abort.
-- Anything scheduled for a round (projectiles, sprint restores, smoke) carries
-- the generation it was created in and must be ignored once it is stale.

local RoundMachine = {}
RoundMachine.__index = RoundMachine

export type Context = {
	playerCount: number,
	runnersTotal: number, -- players who started this round as Runner/Practice and are still present
	runnersActive: number, -- of those, not escaped and not eliminated
	runnersEscaped: number,
}

export type Event = {
	kind: "RoundStarted" | "BattleStarted" | "RoundEnded",
	from: string,
	to: string,
	reason: string?,
	round: number,
	generation: number,
}

export type Timings = { IntermissionTime: number, PreparationTime: number, BattleTime: number }

function RoundMachine.new(timings: Timings)
	local self = setmetatable({}, RoundMachine)
	self.timings = timings
	self.phase = "Intermission"
	self.timeLeft = timings.IntermissionTime
	self.round = 0
	self.generation = 0
	self.waiting = true -- true while Intermission is paused for lack of players
	self.lastEndReason = nil :: string?
	return self
end

function RoundMachine:_go(phase: string, kind: any, reason: string?, events: { Event })
	local from = self.phase
	self.phase = phase
	if phase == "Intermission" then
		self.timeLeft = self.timings.IntermissionTime
		self.generation += 1
		self.lastEndReason = reason
	elseif phase == "Preparation" then
		self.timeLeft = self.timings.PreparationTime
		self.round += 1
		self.generation += 1
	elseif phase == "Battle" then
		self.timeLeft = self.timings.BattleTime
	end
	table.insert(events, {
		kind = kind,
		from = from,
		to = phase,
		reason = reason,
		round = self.round,
		generation = self.generation,
	})
end

local function battleEndReason(ctx: Context): string?
	if ctx.playerCount <= 0 then
		return "NoPlayers"
	end
	if ctx.runnersTotal <= 0 then
		return "NoRunners"
	end
	if ctx.runnersActive <= 0 then
		if ctx.runnersEscaped >= ctx.runnersTotal then
			return "AllEscaped"
		elseif ctx.runnersEscaped <= 0 then
			return "AllEliminated"
		end
		return "RunnersDone"
	end
	return nil
end

-- Advances at most one transition per call. Returns a list of events.
function RoundMachine:step(dt: number, ctx: Context): { Event }
	local events: { Event } = {}
	if type(dt) ~= "number" or dt ~= dt or dt < 0 or dt == math.huge then
		dt = 0
	end
	dt = math.min(dt, 1) -- a long hitch must not skip whole phases

	if self.phase == "Intermission" then
		if ctx.playerCount <= 0 then
			self.waiting = true
			self.timeLeft = self.timings.IntermissionTime
			return events
		end
		self.waiting = false
		self.timeLeft -= dt
		if self.timeLeft <= 0 then
			self:_go("Preparation", "RoundStarted", nil, events)
		end
	elseif self.phase == "Preparation" then
		if ctx.playerCount <= 0 then
			self:_go("Intermission", "RoundEnded", "NoPlayers", events)
			return events
		end
		self.timeLeft -= dt
		if self.timeLeft <= 0 then
			self:_go("Battle", "BattleStarted", nil, events)
		end
	elseif self.phase == "Battle" then
		local reason = battleEndReason(ctx)
		if reason then
			self:_go("Intermission", "RoundEnded", reason, events)
			return events
		end
		self.timeLeft -= dt
		if self.timeLeft <= 0 then
			self:_go("Intermission", "RoundEnded", "TimeUp", events)
		end
	end
	return events
end

-- Abort the current round (e.g. admin reset). Idempotent in effect:
-- calling it while already in Intermission only restarts the countdown.
function RoundMachine:forceReset(reason: string?): { Event }
	local events: { Event } = {}
	if self.phase == "Intermission" then
		self.timeLeft = self.timings.IntermissionTime
		return events
	end
	self:_go("Intermission", "RoundEnded", reason or "Reset", events)
	return events
end

-- 0 at battle start, 1 at battle end; 0 outside Battle.
function RoundMachine:battleProgress(): number
	if self.phase ~= "Battle" or self.timings.BattleTime <= 0 then
		return 0
	end
	return math.clamp(1 - self.timeLeft / self.timings.BattleTime, 0, 1)
end

function RoundMachine:displayTime(): number
	return math.max(0, math.ceil(self.timeLeft))
end

return RoundMachine
