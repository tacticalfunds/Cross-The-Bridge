return function(T, M)
	local RM = M.RoundMachine
	local timings = { IntermissionTime = 8, PreparationTime = 12, BattleTime = 120 }
	local function ctx(players, total, active, escaped)
		return { playerCount = players, runnersTotal = total or 0, runnersActive = active or 0, runnersEscaped = escaped or 0 }
	end
	local function run(m, seconds, c)
		local events = {}
		for _ = 1, math.floor(seconds * 10 + 0.5) do
			for _, e in ipairs(m:step(0.1, c)) do
				table.insert(events, e)
			end
		end
		return events
	end

	T.describe("RoundMachine", function()
		T.it("waits in Intermission with no players and does not count down", function()
			local m = RM.new(timings)
			run(m, 30, ctx(0))
			T.eq(m.phase, "Intermission")
			T.ok(m.waiting)
			T.eq(m.timeLeft, 8)
		end)

		T.it("Intermission -> Preparation -> Battle -> TimeUp", function()
			local m = RM.new(timings)
			local c = ctx(2, 1, 1, 0)
			local ev = run(m, 8.05, c)
			T.eq(m.phase, "Preparation")
			T.eq(ev[1].kind, "RoundStarted")
			T.eq(m.round, 1)
			run(m, 12.05, c)
			T.eq(m.phase, "Battle")
			ev = run(m, 120.1, c)
			T.eq(m.phase, "Intermission")
			T.eq(ev[#ev].reason, "TimeUp")
		end)

		T.it("ends Battle when all runners escape / are eliminated / mixed", function()
			for _, case in ipairs({ { 2, 0, 2, "AllEscaped" }, { 2, 0, 0, "AllEliminated" }, { 2, 0, 1, "RunnersDone" }, { 0, 0, 0, "NoRunners" } }) do
				local m = RM.new(timings)
				run(m, 20.2, ctx(3, 2, 2, 0))
				T.eq(m.phase, "Battle")
				local ev = m:step(0.1, ctx(3, case[1], case[2], case[3]))
				T.eq(m.phase, "Intermission")
				T.eq(ev[1].reason, case[4])
			end
		end)

		T.it("aborts Preparation and Battle when everyone leaves", function()
			local m = RM.new(timings)
			run(m, 8.05, ctx(1, 1, 1))
			T.eq(m.phase, "Preparation")
			local ev = m:step(0.1, ctx(0))
			T.eq(ev[1].reason, "NoPlayers")
			T.eq(m.phase, "Intermission")
		end)

		T.it("bumps generation on every start and end so stale work can be cancelled", function()
			local m = RM.new(timings)
			local g0 = m.generation
			run(m, 8.05, ctx(1, 1, 1))
			local g1 = m.generation
			T.ok(g1 > g0)
			run(m, 12.05, ctx(1, 1, 1))
			T.eq(m.generation, g1, "battle start keeps generation of the round")
			m:step(0.1, ctx(1, 1, 0, 1))
			T.ok(m.generation > g1)
		end)

		T.it("ignores NaN, negative and huge dt; one transition per step", function()
			local m = RM.new(timings)
			m:step(0 / 0, ctx(1))
			m:step(-5, ctx(1))
			T.eq(m.timeLeft, 8)
			m:step(math.huge, ctx(1))
			T.eq(m.timeLeft, 8)
			local ev = m:step(1e9, ctx(1, 1, 1))
			T.ok(#ev <= 1)
		end)

		T.it("forceReset is idempotent", function()
			local m = RM.new(timings)
			run(m, 20.2, ctx(1, 1, 1))
			T.eq(m.phase, "Battle")
			local e1 = m:forceReset("Reset")
			local g = m.generation
			local e2 = m:forceReset("Reset")
			T.eq(#e1, 1)
			T.eq(#e2, 0)
			T.eq(m.generation, g)
			T.eq(m.phase, "Intermission")
			T.eq(m.timeLeft, 8)
		end)

		T.it("battleProgress spans 0..1 only in Battle", function()
			local m = RM.new(timings)
			T.eq(m:battleProgress(), 0)
			run(m, 20.2, ctx(1, 1, 1))
			run(m, 60, ctx(1, 1, 1))
			T.near(m:battleProgress(), 0.5, 0.01)
		end)
	end)
end
