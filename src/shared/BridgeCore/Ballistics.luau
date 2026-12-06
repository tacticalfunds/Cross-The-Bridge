--!strict
-- Shell flight, scatter, damage falloff and difficulty curves. Pure.

local Ballistics = {}

function Ballistics.lerp(a: number, b: number, t: number): number
	return a + (b - a) * math.clamp(t, 0, 1)
end

function Ballistics.flightTime(distance: number, speed: number, minT: number, maxT: number): number
	if speed <= 0 or distance ~= distance then
		return maxT
	end
	return math.clamp(distance / speed, minT, maxT)
end

-- Point on a parabolic arc at s in [0,1]. Returns x, y, z.
function Ballistics.arcPoint(origin: any, target: any, s: number, arcHeight: number): (number, number, number)
	s = math.clamp(s, 0, 1)
	local x = origin.X + (target.X - origin.X) * s
	local y = origin.Y + (target.Y - origin.Y) * s + 4 * arcHeight * s * (1 - s)
	local z = origin.Z + (target.Z - origin.Z) * s
	return x, y, z
end

-- Uniform random offset in a horizontal disk. u1, u2 in [0,1).
function Ballistics.scatter(radius: number, u1: number, u2: number): (number, number)
	local r = radius * math.sqrt(math.clamp(u1, 0, 1))
	local a = 2 * math.pi * u2
	return r * math.cos(a), r * math.sin(a)
end

-- Linear falloff from maxDamage at the centre to minDamage at the edge; 0 beyond.
function Ballistics.runnerDamage(distance: number, radius: number, maxDamage: number, minDamage: number): number
	if distance ~= distance or distance >= radius or radius <= 0 then
		return 0
	end
	local t = math.clamp(distance / radius, 0, 1)
	return math.floor(maxDamage + (minDamage - maxDamage) * t + 0.5)
end

function Ballistics.scatterRadius(progress: number, startR: number, endR: number): number
	return Ballistics.lerp(startR, endR, progress)
end

function Ballistics.fireInterval(progress: number, startI: number, endI: number): number
	return Ballistics.lerp(startI, endI, progress)
end

return Ballistics
