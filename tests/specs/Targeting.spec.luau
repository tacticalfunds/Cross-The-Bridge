return function(T, M)
	local TG = M.Targeting
	local v = M.TestKit.v
	local weights = M.Config.Targeting

	local function cand(name, x, opts)
		opts = opts or {}
		return {
			name = name,
			aim = v(x, 0, opts.z or 0),
			route = opts.route or TG.routeForName(name),
			index = TG.indexForName(name),
			healthPct = opts.health or 1,
			destroyed = opts.destroyed or false,
			pending = opts.pending or false,
			safe = opts.safe or false,
		}
	end

	local function params(cands, extra)
		local p = {
			cannonPos = v(0, 50, -100),
			maxRange = 1000,
			candidates = cands,
			runners = {},
			inFlight = {},
			lastTargeted = {},
			routeShots = {},
			now = 100,
			weights = weights,
			rng = M.TestKit.rng(7),
		}
		for k, val in pairs(extra or {}) do
			p[k] = val
		end
		return p
	end

	T.describe("Targeting", function()
		T.it("classifies Place1 names into routes and safe zones", function()
			T.eq(TG.routeForName("Segment07"), "Main")
			T.eq(TG.routeForName("TollPlatform2"), "Main")
			T.eq(TG.routeForName("RuinedTollhouse"), "Main")
			T.eq(TG.routeForName("LowerWalkway12"), "Lower")
			T.eq(TG.routeForName("Shortcut3"), "Shortcut")
			T.ok(TG.isSafe("Segment01", 20, 2, 1))
			T.ok(TG.isSafe("Segment02", 20, 2, 1))
			T.ok(not TG.isSafe("Segment03", 20, 2, 1))
			T.ok(TG.isSafe("Segment20", 20, 2, 1))
			T.ok(not TG.isSafe("LowerWalkway1", 20, 2, 1))
		end)

		T.it("never picks destroyed, collapsing, safe, out-of-range or in-flight sections", function()
			local cands = {
				cand("Segment05", 0, { destroyed = true }),
				cand("Segment06", 10, { pending = true }),
				cand("Segment01", 20, { safe = true }),
				cand("Segment07", 5000),
				cand("Segment08", 30),
				cand("Segment09", 40),
			}
			for seed = 1, 50 do
				local pick = TG.choose(params(cands, { rng = M.TestKit.rng(seed), inFlight = { { name = "Segment08", pos = v(30, 0, 0) } } }))
				T.eq(pick.name, "Segment09")
			end
		end)

		T.it("returns nil when nothing is left", function()
			T.eq(TG.choose(params({ cand("Segment05", 0, { destroyed = true }) })), nil)
			T.eq(TG.choose(params({})), nil)
		end)

		T.it("is deterministic for a given rng", function()
			local cands = {}
			for i = 3, 19 do
				table.insert(cands, cand(("Segment%02d"):format(i), i * 10))
			end
			local a = TG.choose(params(cands, { rng = M.TestKit.rng(42) }))
			local b = TG.choose(params(cands, { rng = M.TestKit.rng(42) }))
			T.eq(a.name, b.name)
		end)

		T.it("pressures sections near unsmoked runners, but not smoked ones", function()
			local cands = { cand("Segment05", 0), cand("Segment15", 200) }
			local near = TG.score(params(cands, { runners = { { pos = v(0, 0, 0), smoked = false } } }))
			T.ok(near[1].weight > near[2].weight)
			local smoked = TG.score(params(cands, { runners = { { pos = v(0, 0, 0), smoked = true } } }))
			T.near(smoked[1].weight, smoked[2].weight)
		end)

		T.it("balances routes: under-shot routes get more weight", function()
			local cands = { cand("Segment05", 0), cand("LowerWalkway5", 0, { z = 30 }) }
			local s = TG.score(params(cands, { routeShots = { Main = 9, Lower = 1 } }))
			T.ok(s[2].weight > s[1].weight)
		end)

		T.it("penalises recent targets and stacking near in-flight shells", function()
			local cands = { cand("Segment05", 0), cand("Segment06", 100) }
			local s = TG.score(params(cands, { lastTargeted = { Segment05 = 95 } }))
			T.ok(s[1].weight < s[2].weight)
			s = TG.score(params(cands, { inFlight = { { name = "x", pos = v(2, 0, 0) } } }))
			T.ok(s[1].weight < s[2].weight)
		end)

		T.it("spreads picks across many sections over many shots", function()
			local cands = {}
			for i = 3, 19 do
				table.insert(cands, cand(("Segment%02d"):format(i), i * 10))
			end
			local rng = M.TestKit.rng(3)
			local hits = {}
			local distinct = 0
			for _ = 1, 200 do
				local pick = TG.choose(params(cands, { rng = rng }))
				if not hits[pick.name] then
					distinct += 1
				end
				hits[pick.name] = (hits[pick.name] or 0) + 1
			end
			T.ok(distinct >= 12, "distinct " .. distinct)
		end)
	end)
end
