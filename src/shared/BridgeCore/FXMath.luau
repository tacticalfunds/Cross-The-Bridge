--!strict
-- Pure maths for the cosmetic impact effect (client-side). No Roblox globals.

local FXMath = {}

-- Camera shake strength 0..1 from distance to the blast.
function FXMath.shakeStrength(distance: number, fullWithin: number, noneBeyond: number): number
	if distance ~= distance or distance >= noneBeyond then
		return 0
	end
	if distance <= fullWithin then
		return 1
	end
	return 1 - (distance - fullWithin) / (noneBeyond - fullWithin)
end

-- Decaying shake offset at time t (seconds) of a shake lasting `duration`.
-- n1/n2 in [-1,1] are noise samples. Returns x, y in studs.
function FXMath.shakeOffset(strength: number, t: number, duration: number, maxStuds: number, n1: number, n2: number): (number, number)
	if t >= duration or strength <= 0 then
		return 0, 0
	end
	local decay = (1 - t / duration) ^ 2
	local a = strength * maxStuds * decay
	return a * math.clamp(n1, -1, 1), a * math.clamp(n2, -1, 1)
end

-- Debris count scaled by graphics quality (1..10) and how many effects are live.
function FXMath.debrisCount(base: number, quality: number, liveEffects: number): number
	local q = math.clamp((quality or 10) / 10, 0.2, 1)
	local crowd = if liveEffects >= 4 then 0.4 elseif liveEffects >= 2 then 0.7 else 1
	return math.max(2, math.floor(base * q * crowd + 0.5))
end

-- Launch velocity for debris piece i of n: even spread around the circle with
-- jitter u in [0,1). Returns vx, vy, vz.
function FXMath.debrisVelocity(i: number, n: number, speed: number, up: number, u: number): (number, number, number)
	local angle = (i / math.max(n, 1)) * 2 * math.pi + (u - 0.5) * 0.8
	local s = speed * (0.6 + 0.6 * u)
	return math.cos(angle) * s, up * (0.7 + 0.6 * u), math.sin(angle) * s
end

-- Simple ballistic step. Returns new position and velocity components.
function FXMath.step(px: number, py: number, pz: number, vx: number, vy: number, vz: number, gravity: number, dt: number)
	vy -= gravity * dt
	return px + vx * dt, py + vy * dt, pz + vz * dt, vx, vy, vz
end

-- Concussion strength 0..1 for screen effects: full inside `inner`, fading to 0 at `outer`.
function FXMath.concussion(distance: number, inner: number, outer: number): number
	return FXMath.shakeStrength(distance, inner, outer)
end

-- Shockwave ring diameter at time t: fast ease-out from start to finish size.
function FXMath.shockwaveSize(t: number, duration: number, startSize: number, endSize: number): number
	local k = math.clamp(t / duration, 0, 1)
	local eased = 1 - (1 - k) ^ 3
	return startSize + (endSize - startSize) * eased
end

-- Walk speed to restore after a daze: sprint speed if a sprint is still running.
function FXMath.restoreSpeed(now: number, sprintUntil: number?, runSpeed: number, sprintSpeed: number): number
	if type(sprintUntil) == "number" and now < sprintUntil then
		return sprintSpeed
	end
	return runSpeed
end

return FXMath
