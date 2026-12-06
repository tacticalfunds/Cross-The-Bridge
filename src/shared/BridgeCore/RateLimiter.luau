--!strict
-- Token-bucket rate limiter and simple cooldowns, with an injected clock.

local RateLimiter = {}
RateLimiter.__index = RateLimiter

export type Rule = { capacity: number, perSecond: number }

function RateLimiter.new(rules: { [string]: Rule })
	return setmetatable({ rules = rules, buckets = {} :: { [string]: { tokens: number, at: number } } }, RateLimiter)
end

-- key: per-player identity, kind: rule name (falls back to "Default")
function RateLimiter:allow(key: string, kind: string, now: number): boolean
	if type(now) ~= "number" or now ~= now then
		return false
	end
	local rule = self.rules[kind] or self.rules.Default
	if not rule then
		return true
	end
	local id = key .. "|" .. kind
	local b = self.buckets[id]
	if not b then
		b = { tokens = rule.capacity, at = now }
		self.buckets[id] = b
	end
	local elapsed = now - b.at
	if elapsed < 0 or elapsed ~= elapsed then
		elapsed = 0 -- clock went backwards or NaN: refill nothing
	end
	b.tokens = math.min(rule.capacity, b.tokens + elapsed * rule.perSecond)
	b.at = now
	if b.tokens >= 1 then
		b.tokens -= 1
		return true
	end
	return false
end

function RateLimiter:forget(key: string)
	local prefix = key .. "|"
	for id in pairs(self.buckets) do
		if string.sub(id, 1, #prefix) == prefix then
			self.buckets[id] = nil
		end
	end
end

local Cooldown = {}
Cooldown.__index = Cooldown

function Cooldown.new()
	return setmetatable({ readyAt = {} :: { [string]: number } }, Cooldown)
end

function Cooldown:ready(key: string, now: number): boolean
	local t = self.readyAt[key]
	return t == nil or now >= t
end

-- Returns true and starts the cooldown if ready.
function Cooldown:try(key: string, now: number, duration: number): boolean
	if not self:ready(key, now) then
		return false
	end
	self.readyAt[key] = now + duration
	return true
end

function Cooldown:clear(key: string?)
	if key then
		self.readyAt[key] = nil
	else
		table.clear(self.readyAt)
	end
end

RateLimiter.Cooldown = Cooldown
return RateLimiter
