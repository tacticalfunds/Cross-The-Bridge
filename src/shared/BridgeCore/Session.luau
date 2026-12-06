--!strict
-- Player/roster model: roles, attacker rotation, per-round inventories,
-- escape/elimination bookkeeping. Pure; players are keyed by a string id
-- (the server uses tostring(UserId)).

local Session = {}
Session.__index = Session

export type Record = {
	id: string,
	role: string, -- Runner | Attacker | Spectator | Practice
	roundRole: string?, -- role this player started the current round with
	joinOrder: number,
	attackCount: number,
	lastAttackRound: number,
	inventory: { [string]: number },
	escaped: boolean,
	eliminated: boolean,
	cannon: number?,
}

export type Settings = {
	Abilities: { [string]: number },
	PlayersPerAttacker: number,
	MaxAttackers: number,
	PracticeRespawnOnFall: boolean,
}

local RUNNER_ROLES = { Runner = true, Practice = true }

function Session.isRunnerRole(role: string?): boolean
	return role ~= nil and RUNNER_ROLES[role] == true
end

function Session.new(settings: Settings)
	local self = setmetatable({}, Session)
	self.settings = settings
	self.players = {} :: { [string]: Record }
	self.nextOrder = 0
	self.round = 0
	return self
end

function Session:_freshInventory(): { [string]: number }
	local inv = {}
	for k, v in pairs(self.settings.Abilities) do
		inv[k] = v
	end
	return inv
end

function Session:get(id: string): Record?
	return self.players[id]
end

function Session:count(): number
	local n = 0
	for _ in pairs(self.players) do
		n += 1
	end
	return n
end

-- Ids ordered by join order (stable, deterministic).
function Session:ids(): { string }
	local list = {}
	for id in pairs(self.players) do
		table.insert(list, id)
	end
	table.sort(list, function(a, b)
		return self.players[a].joinOrder < self.players[b].joinOrder
	end)
	return list
end

-- Late joiners: Runner during Preparation (round not started yet), otherwise
-- Spectator until the next round assigns roles. Joining twice is a no-op.
function Session:join(id: string, phase: string): Record
	local existing = self.players[id]
	if existing then
		return existing
	end
	self.nextOrder += 1
	local rec: Record = {
		id = id,
		role = "Spectator",
		roundRole = nil,
		joinOrder = self.nextOrder,
		attackCount = 0,
		lastAttackRound = -1,
		inventory = {},
		escaped = false,
		eliminated = false,
		cannon = nil,
	}
	self.players[id] = rec
	if phase == "Preparation" then
		rec.role = "Runner"
		rec.roundRole = "Runner"
		rec.inventory = self:_freshInventory()
	end
	return rec
end

-- Removes the player; returns the record (so callers can free its cannon) or nil.
function Session:leave(id: string): Record?
	local rec = self.players[id]
	self.players[id] = nil
	return rec
end

function Session:attackerCountFor(n: number): number
	if n <= 1 then
		return 0
	end
	local k = math.floor(n / math.max(1, self.settings.PlayersPerAttacker))
	k = math.clamp(k, 1, self.settings.MaxAttackers)
	return math.min(k, n - 1) -- always leave at least one runner
end

-- Assigns roles for a new round. Attackers are those who attacked least
-- recently (never-attacked first), then fewest attacks, then join order.
-- Returns { [id] = role }.
function Session:assignRoles(round: number): { [string]: string }
	self.round = round
	local ids = self:ids()
	local result = {}
	for _, id in ipairs(ids) do
		local rec = self.players[id]
		rec.escaped = false
		rec.eliminated = false
		rec.cannon = nil
		rec.inventory = {}
	end
	if #ids == 1 then
		local rec = self.players[ids[1]]
		rec.role = "Practice"
		rec.roundRole = "Practice"
		rec.inventory = self:_freshInventory()
		result[rec.id] = rec.role
		return result
	end
	local order = table.clone(ids)
	table.sort(order, function(a, b)
		local ra, rb = self.players[a], self.players[b]
		if ra.lastAttackRound ~= rb.lastAttackRound then
			return ra.lastAttackRound < rb.lastAttackRound
		end
		if ra.attackCount ~= rb.attackCount then
			return ra.attackCount < rb.attackCount
		end
		return ra.joinOrder < rb.joinOrder
	end)
	local k = self:attackerCountFor(#ids)
	for i, id in ipairs(order) do
		local rec = self.players[id]
		if i <= k then
			rec.role = "Attacker"
			rec.cannon = i
			rec.attackCount += 1
			rec.lastAttackRound = round
		else
			rec.role = "Runner"
			rec.inventory = self:_freshInventory()
		end
		rec.roundRole = rec.role
		result[id] = rec.role
	end
	return result
end

-- Between rounds everyone waits as a spectator with no items. Idempotent.
function Session:clearRound()
	for _, rec in pairs(self.players) do
		rec.role = "Spectator"
		rec.roundRole = nil
		rec.inventory = {}
		rec.escaped = false
		rec.eliminated = false
		rec.cannon = nil
	end
end

function Session:isActiveRunner(id: string): boolean
	local rec = self.players[id]
	return rec ~= nil and Session.isRunnerRole(rec.role) and not rec.escaped and not rec.eliminated
end

function Session:itemCount(id: string, item: string): number
	local rec = self.players[id]
	if not rec then
		return 0
	end
	return rec.inventory[item] or 0
end

-- Checks an ability may be used now (does not consume).
function Session:canUse(id: string, item: string, phase: string): (boolean, string?)
	local rec = self.players[id]
	if not rec then
		return false, "NotInGame"
	end
	if phase ~= "Battle" then
		return false, "NotBattle"
	end
	if not self:isActiveRunner(id) then
		return false, "NotRunner"
	end
	if (rec.inventory[item] or 0) <= 0 then
		return false, "NoneLeft"
	end
	return true, nil
end

function Session:consume(id: string, item: string): boolean
	local rec = self.players[id]
	if not rec or (rec.inventory[item] or 0) <= 0 then
		return false
	end
	rec.inventory[item] -= 1
	return true
end

-- Returns true only the first time a runner escapes this round (award once).
function Session:markEscaped(id: string): boolean
	if not self:isActiveRunner(id) then
		return false
	end
	local rec = self.players[id] :: Record
	rec.escaped = true
	return true
end

-- Returns "Eliminated" (now spectator), "Respawn" (solo practice) or nil.
function Session:markEliminated(id: string): string?
	if not self:isActiveRunner(id) then
		return nil
	end
	local rec = self.players[id] :: Record
	if rec.role == "Practice" and self.settings.PracticeRespawnOnFall then
		return "Respawn"
	end
	rec.eliminated = true
	rec.role = "Spectator"
	rec.inventory = {}
	return "Eliminated"
end

function Session:setRole(id: string, role: string)
	local rec = self.players[id]
	if rec then
		rec.role = role
	end
end

function Session:setCannon(id: string, index: number?)
	local rec = self.players[id]
	if rec then
		rec.cannon = index
	end
end

function Session:cannonOccupant(index: number): string?
	for id, rec in pairs(self.players) do
		if rec.cannon == index and rec.role == "Attacker" then
			return id
		end
	end
	return nil
end

-- Attacker gives up their cannon; it keeps firing automatically.
function Session:leaveCannon(id: string): number?
	local rec = self.players[id]
	if not rec or rec.role ~= "Attacker" then
		return nil
	end
	local idx = rec.cannon
	rec.cannon = nil
	rec.role = "Spectator"
	return idx
end

-- Solo only: become a practice runner mid-round with a fresh kit.
function Session:becomePractice(id: string): (boolean, string?)
	local rec = self.players[id]
	if not rec then
		return false, "NotInGame"
	end
	if self:count() ~= 1 then
		return false, "SoloOnly"
	end
	rec.role = "Practice"
	rec.roundRole = "Practice"
	rec.cannon = nil
	rec.escaped = false
	rec.eliminated = false
	rec.inventory = self:_freshInventory()
	return true, nil
end

function Session:counts(): (number, number, number)
	local total, active, escaped = 0, 0, 0
	for _, rec in pairs(self.players) do
		if Session.isRunnerRole(rec.roundRole) then
			total += 1
			if rec.escaped then
				escaped += 1
			elseif not rec.eliminated then
				active += 1
			end
		end
	end
	return total, active, escaped
end

return Session
