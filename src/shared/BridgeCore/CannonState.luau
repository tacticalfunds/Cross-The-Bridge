--!strict
-- Ammo / timing state for one cannon. Pure, clock injected.
-- Fires only during Battle, every FireInterval seconds; after the last of
-- `Shells` it pauses RestockTime seconds and refills to full.

local CannonState = {}
CannonState.__index = CannonState

export type Settings = {
	Shells: number,
	RestockTime: number,
	FireInterval: number,
	FirstShotDelay: number,
	CannonStagger: number,
	AimHoldTime: number,
	AutoFire: boolean,
}

function CannonState.new(index: number, settings: Settings)
	local self = setmetatable({}, CannonState)
	self.index = index
	self.settings = settings
	self.ammo = settings.Shells
	self.reloadUntil = 0
	self.nextFireAt = math.huge
	self.shotsFired = 0
	self.aim = nil :: any
	self.aimAt = -math.huge
	self.interval = settings.FireInterval
	return self
end

-- New round: full ammo, nothing scheduled. Idempotent.
function CannonState:resetRound()
	self.ammo = self.settings.Shells
	self.reloadUntil = 0
	self.nextFireAt = math.huge
	self.shotsFired = 0
	self.aim = nil
	self.aimAt = -math.huge
end

function CannonState:onBattleStart(now: number)
	self:resetRound()
	self.nextFireAt = now + self.settings.FirstShotDelay + (self.index - 1) * self.settings.CannonStagger
end

function CannonState:setInterval(seconds: number)
	if type(seconds) == "number" and seconds == seconds and seconds >= 0.5 then
		self.interval = seconds
	end
end

-- Returns true if it restocked on this call.
function CannonState:update(now: number): boolean
	if self.ammo <= 0 and self.reloadUntil > 0 and now >= self.reloadUntil then
		self.ammo = self.settings.Shells
		self.reloadUntil = 0
		-- first shot after restock is one interval later, not instant
		self.nextFireAt = math.max(self.nextFireAt, now)
		return true
	end
	return false
end

function CannonState:isReloading(now: number): boolean
	return self.ammo <= 0 and now < self.reloadUntil
end

function CannonState:canFire(now: number, phase: string): boolean
	return self.settings.AutoFire
		and phase == "Battle"
		and self.ammo > 0
		and now >= self.nextFireAt
end

function CannonState:fire(now: number)
	self.ammo -= 1
	self.shotsFired += 1
	self.nextFireAt = now + self.interval
	if self.ammo <= 0 then
		self.ammo = 0
		self.reloadUntil = now + self.settings.RestockTime
	end
end

function CannonState:setAim(target: any, now: number)
	self.aim = target
	self.aimAt = now
end

function CannonState:clearAim()
	self.aim = nil
	self.aimAt = -math.huge
end

-- Mounted aim, if fresh.
function CannonState:currentAim(now: number): any
	if self.aim ~= nil and now - self.aimAt <= self.settings.AimHoldTime then
		return self.aim
	end
	return nil
end

return CannonState
