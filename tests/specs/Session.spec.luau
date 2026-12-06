return function(T, M)
	local S = M.Session
	local settings = { Abilities = { Repairs = 1, Sprints = 1, Smokes = 1 }, PlayersPerAttacker = 3, MaxAttackers = 3, PracticeRespawnOnFall = true }

	local function roleCount(roles, role)
		local n = 0
		for _, r in pairs(roles) do
			if r == role then
				n += 1
			end
		end
		return n
	end

	T.describe("Session", function()
		T.it("solo player becomes Practice with a full kit", function()
			local s = S.new(settings)
			s:join("1", "Intermission")
			local roles = s:assignRoles(1)
			T.eq(roles["1"], "Practice")
			T.eq(s:itemCount("1", "Repairs"), 1)
			T.ok(s:isActiveRunner("1"))
		end)

		T.it("attacker counts leave at least one runner", function()
			local s = S.new(settings)
			T.eq(s:attackerCountFor(1), 0)
			T.eq(s:attackerCountFor(2), 1)
			T.eq(s:attackerCountFor(3), 1)
			T.eq(s:attackerCountFor(6), 2)
			T.eq(s:attackerCountFor(12), 3)
		end)

		T.it("rotates attackers so everyone attacks before anyone repeats", function()
			local s = S.new(settings)
			for i = 1, 3 do
				s:join(tostring(i), "Intermission")
			end
			local seen = {}
			for round = 1, 3 do
				local roles = s:assignRoles(round)
				T.eq(roleCount(roles, "Attacker"), 1)
				for id, r in pairs(roles) do
					if r == "Attacker" then
						T.ok(not seen[id], "repeat attacker " .. id)
						seen[id] = true
					end
				end
			end
		end)

		T.it("abilities are one-use and only in Battle for active runners", function()
			local s = S.new(settings)
			s:join("1", "Intermission")
			s:join("2", "Intermission")
			local roles = s:assignRoles(1)
			local runner = roles["1"] == "Runner" and "1" or "2"
			local attacker = runner == "1" and "2" or "1"
			T.eq(select(2, s:canUse(runner, "Sprints", "Preparation")), "NotBattle")
			T.eq(select(2, s:canUse(attacker, "Sprints", "Battle")), "NotRunner")
			T.ok(s:canUse(runner, "Sprints", "Battle"))
			T.ok(s:consume(runner, "Sprints"))
			T.ok(not s:consume(runner, "Sprints"))
			T.eq(select(2, s:canUse(runner, "Sprints", "Battle")), "NoneLeft")
			T.eq(select(2, s:canUse("nobody", "Sprints", "Battle")), "NotInGame")
		end)

		T.it("late joiners: Runner during Preparation, Spectator during Battle; double join is a no-op", function()
			local s = S.new(settings)
			local a = s:join("1", "Preparation")
			T.eq(a.role, "Runner")
			T.eq(s:itemCount("1", "Smokes"), 1)
			local b = s:join("2", "Battle")
			T.eq(b.role, "Spectator")
			T.eq(s:join("2", "Preparation"), b)
			T.eq(b.role, "Spectator")
		end)

		T.it("escape is awarded once; eliminated runners become spectators", function()
			local s = S.new(settings)
			for i = 1, 4 do
				s:join(tostring(i), "Intermission")
			end
			local roles = s:assignRoles(1)
			local runners = {}
			for id, r in pairs(roles) do
				if r == "Runner" then
					table.insert(runners, id)
				end
			end
			table.sort(runners)
			T.ok(s:markEscaped(runners[1]))
			T.ok(not s:markEscaped(runners[1]))
			T.eq(s:markEliminated(runners[1]), nil, "escaped can't be eliminated")
			T.eq(s:markEliminated(runners[2]), "Eliminated")
			T.eq(s:get(runners[2]).role, "Spectator")
			T.ok(not s:markEscaped(runners[2]), "eliminated can't escape")
			local total, active, escaped = s:counts()
			T.eq(total, 3)
			T.eq(escaped, 1)
			T.eq(active, 1)
		end)

		T.it("solo practice falls respawn instead of eliminating", function()
			local s = S.new(settings)
			s:join("1", "Intermission")
			s:assignRoles(1)
			T.eq(s:markEliminated("1"), "Respawn")
			T.ok(s:isActiveRunner("1"))
		end)

		T.it("disconnecting attacker frees the cannon; disconnecting runner drops counts", function()
			local s = S.new(settings)
			s:join("1", "Intermission")
			s:join("2", "Intermission")
			local roles = s:assignRoles(1)
			local attacker = roles["1"] == "Attacker" and "1" or "2"
			local runner = attacker == "1" and "2" or "1"
			T.eq(s:cannonOccupant(1), attacker)
			local rec = s:leave(attacker)
			T.eq(rec.cannon, 1)
			T.eq(s:cannonOccupant(1), nil)
			s:leave(runner)
			local total = s:counts()
			T.eq(total, 0)
			T.eq(s:leave("ghost"), nil)
		end)

		T.it("leaveCannon turns attacker into spectator; practice is solo-only", function()
			local s = S.new(settings)
			s:join("1", "Intermission")
			s:join("2", "Intermission")
			local roles = s:assignRoles(1)
			local attacker = roles["1"] == "Attacker" and "1" or "2"
			T.eq(s:leaveCannon(attacker), 1)
			T.eq(s:get(attacker).role, "Spectator")
			T.eq(s:leaveCannon(attacker), nil)
			T.eq(select(2, s:becomePractice(attacker)), "SoloOnly")
		end)

		T.it("clearRound is idempotent and strips kits", function()
			local s = S.new(settings)
			s:join("1", "Intermission")
			s:assignRoles(1)
			s:clearRound()
			s:clearRound()
			T.eq(s:get("1").role, "Spectator")
			T.eq(s:itemCount("1", "Repairs"), 0)
			T.eq((s:counts()), 0)
		end)
	end)
end
