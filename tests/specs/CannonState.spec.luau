return function(T, M)
	local CS = M.CannonState
	local settings = { Shells = 16, RestockTime = 8, FireInterval = 3, FirstShotDelay = 1.5, CannonStagger = 1, AimHoldTime = 1.25, AutoFire = true }

	-- Simulate `seconds` of a phase at 0.05 s resolution; returns fire times.
	local function simulate(c, from, seconds, phase)
		local shots = {}
		local t = from
		while t <= from + seconds do
			c:update(t)
			if c:canFire(t, phase) then
				c:fire(t)
				table.insert(shots, t)
			end
			t += 0.05
		end
		return shots
	end

	T.describe("CannonState", function()
		T.it("never fires outside Battle", function()
			local c = CS.new(1, settings)
			c:onBattleStart(0)
			T.eq(#simulate(c, 0, 30, "Preparation"), 0)
			T.eq(#simulate(c, 0, 30, "Intermission"), 0)
		end)

		T.it("fires every 3 s, 16 shells, then pauses 8 s and restocks", function()
			local c = CS.new(1, settings)
			c:onBattleStart(0)
			local shots = simulate(c, 0, 60, "Battle")
			T.near(shots[1], 1.5, 0.06)
			for i = 2, 16 do
				T.near(shots[i] - shots[i - 1], 3, 0.06, "interval " .. i)
			end
			-- shot 16 at ~46.5 empties the cannon; restock at ~54.5
			T.near(shots[17] - shots[16], 8, 0.06, "restock pause")
			T.eq(c.shotsFired, #shots)
		end)

		T.it("staggers cannons by index", function()
			local a, b, c = CS.new(1, settings), CS.new(2, settings), CS.new(3, settings)
			for _, x in ipairs({ a, b, c }) do
				x:onBattleStart(10)
			end
			T.near(a.nextFireAt, 11.5)
			T.near(b.nextFireAt, 12.5)
			T.near(c.nextFireAt, 13.5)
		end)

		T.it("AutoFire=false disables automatic fire", function()
			local c = CS.new(1, { Shells = 16, RestockTime = 8, FireInterval = 3, FirstShotDelay = 0, CannonStagger = 0, AimHoldTime = 1, AutoFire = false })
			c:onBattleStart(0)
			T.eq(#simulate(c, 0, 10, "Battle"), 0)
		end)

		T.it("mounted aim expires after AimHoldTime", function()
			local c = CS.new(1, settings)
			c:setAim({ X = 1, Y = 2, Z = 3 }, 10)
			T.ok(c:currentAim(11) ~= nil)
			T.eq(c:currentAim(11.3), nil)
		end)

		T.it("resetRound is idempotent and refills", function()
			local c = CS.new(1, settings)
			c:onBattleStart(0)
			simulate(c, 0, 10, "Battle")
			c:resetRound()
			c:resetRound()
			T.eq(c.ammo, 16)
			T.eq(c.reloadUntil, 0)
			T.eq(c.nextFireAt, math.huge)
			T.ok(not c:canFire(1e6, "Battle"), "no fire until next battle start")
		end)

		T.it("rejects silly intervals", function()
			local c = CS.new(1, settings)
			c:setInterval(0 / 0)
			c:setInterval(0.1)
			T.eq(c.interval, 3)
			c:setInterval(2.4)
			T.eq(c.interval, 2.4)
		end)
	end)
end
