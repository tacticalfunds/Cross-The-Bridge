--!strict
-- Pure rules for visible per-hit bridge damage (dents and blast holes).
-- The real structural damage stays in BridgePhysics; this only decides how
-- far planks bend and which planks get knocked out.

local DentMath = {}

export type Settings = {
	DentRadius: number,
	DentDepth: number, -- studs of drop at the blast centre
	DentMaxTilt: number, -- degrees at the blast centre
	DentMaxTotal: number, -- cap on accumulated drop per plank
	HoleRadius: number,
	HolesPerHit: number,
	MaxHolesPerSection: number,
	HoleHealthFraction: number, -- holes only when section health <= this
}

-- Drop (studs, positive = down) and tilt (degrees toward the blast) for a plank
-- `distance` studs from the blast, given how much it has already dropped.
function DentMath.dent(distance: number, already: number, s: Settings): (number, number)
	if distance ~= distance or distance >= s.DentRadius then
		return 0, 0
	end
	local k = 1 - distance / s.DentRadius
	local drop = s.DentDepth * k * k
	drop = math.min(drop, math.max(0, s.DentMaxTotal - already))
	if drop <= 0 then
		return 0, 0
	end
	return drop, s.DentMaxTilt * k
end

-- Which planks to knock out. candidates: { {key, distance, holed} } for ONE
-- section, healthFraction is that section's Health/MaxHealth, holesSoFar the
-- section's current hole count. Returns keys, nearest first.
function DentMath.pickHoles(
	candidates: { { key: any, distance: number, holed: boolean } },
	healthFraction: number,
	holesSoFar: number,
	s: Settings
): { any }
	if healthFraction ~= healthFraction or healthFraction > s.HoleHealthFraction then
		return {}
	end
	local room = math.min(s.HolesPerHit, s.MaxHolesPerSection - holesSoFar)
	if room <= 0 then
		return {}
	end
	local eligible = {}
	for _, c in ipairs(candidates) do
		if not c.holed and c.distance < s.HoleRadius then
			table.insert(eligible, c)
		end
	end
	table.sort(eligible, function(a, b)
		return a.distance < b.distance
	end)
	local out = {}
	for i = 1, math.min(room, #eligible) do
		out[i] = eligible[i].key
	end
	return out
end

return DentMath
