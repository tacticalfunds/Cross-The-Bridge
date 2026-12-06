--!strict
-- Fair automatic target selection for unattended cannons. Pure.
--
-- Each surviving, non-safe, in-range bridge section gets a weight:
--   1
--   + RunnerPressure * (closeness of the nearest unsmoked runner, 0..1)
--   + RouteBalance   * (1 - share of this round's shots that hit its route)
--   + DamagedBias    * (1 - healthPct)
--   - RecentPenalty  if it was targeted within RecentWindow seconds
--   - ClaimPenalty   if an in-flight shell lands within ClaimRadius
-- Exact duplicates of an in-flight target are excluded. The final pick is a
-- weighted random draw (rng injected) so cannons are pressuring but never
-- perfectly predictable or perfectly lethal.

local Targeting = {}

export type Weights = {
	RunnerPressure: number,
	PressureRadius: number,
	RouteBalance: number,
	DamagedBias: number,
	RecentPenalty: number,
	RecentWindow: number,
	ClaimRadius: number,
	ClaimPenalty: number,
	MinWeight: number,
}

export type Params = {
	cannonPos: any,
	maxRange: number,
	candidates: { any }, -- Types.Candidate
	runners: { { pos: any, smoked: boolean } },
	inFlight: { { name: string, pos: any } },
	lastTargeted: { [string]: number },
	routeShots: { [string]: number },
	now: number,
	weights: Weights,
	rng: () -> number,
}

local function dist(a: any, b: any): number
	local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Returns { candidate, weight } list of eligible sections.
function Targeting.score(p: Params): { { candidate: any, weight: number } }
	local w = p.weights
	local claimed = {}
	for _, f in ipairs(p.inFlight) do
		claimed[f.name] = true
	end
	local totalShots = 0
	for _, n in pairs(p.routeShots) do
		totalShots += n
	end
	local routesPresent = {}
	local routeCount = 0
	for _, c in ipairs(p.candidates) do
		if not routesPresent[c.route] then
			routesPresent[c.route] = true
			routeCount += 1
		end
	end

	local out = {}
	for _, c in ipairs(p.candidates) do
		if c.destroyed or c.pending or c.safe or claimed[c.name] then
			continue
		end
		if dist(c.aim, p.cannonPos) > p.maxRange then
			continue
		end
		local weight = 1

		local best = 0
		for _, r in ipairs(p.runners) do
			if not r.smoked then
				local d = dist(r.pos, c.aim)
				if d < w.PressureRadius then
					best = math.max(best, 1 - d / w.PressureRadius)
				end
			end
		end
		weight += w.RunnerPressure * best

		if totalShots > 0 and routeCount > 1 then
			local share = (p.routeShots[c.route] or 0) / totalShots
			weight += w.RouteBalance * (1 - share)
		end

		weight += w.DamagedBias * (1 - math.clamp(c.healthPct, 0, 1))

		local last = p.lastTargeted[c.name]
		if last and p.now - last < w.RecentWindow then
			weight -= w.RecentPenalty
		end

		for _, f in ipairs(p.inFlight) do
			if dist(f.pos, c.aim) < w.ClaimRadius then
				weight -= w.ClaimPenalty
				break
			end
		end

		table.insert(out, { candidate = c, weight = math.max(weight, w.MinWeight) })
	end
	return out
end

function Targeting.choose(p: Params): any?
	local scored = Targeting.score(p)
	if #scored == 0 then
		return nil
	end
	local total = 0
	for _, s in ipairs(scored) do
		total += s.weight
	end
	local roll = math.clamp(p.rng(), 0, 0.999999) * total
	for _, s in ipairs(scored) do
		roll -= s.weight
		if roll < 0 then
			return s.candidate
		end
	end
	return scored[#scored].candidate
end

-- Route classification from the existing Place1 naming scheme.
function Targeting.routeForName(name: string): string
	if string.find(name, "^LowerWalkway") then
		return "Lower"
	elseif string.find(name, "^Shortcut") then
		return "Shortcut"
	end
	return "Main" -- SegmentNN, TollPlatformN, RuinedTollhouse
end

function Targeting.indexForName(name: string): number
	local n = string.match(name, "(%d+)$")
	return n and tonumber(n) or 0
end

-- Main SegmentNN within the first `safeStart` or last `safeEnd` sections are safe.
function Targeting.isSafe(name: string, mainCount: number, safeStart: number, safeEnd: number): boolean
	if not string.find(name, "^Segment%d+$") then
		return false
	end
	local i = Targeting.indexForName(name)
	return i <= safeStart or i > mainCount - safeEnd
end

return Targeting
