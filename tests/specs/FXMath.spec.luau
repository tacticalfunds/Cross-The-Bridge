return function(T, M)
	local F = M.FXMath
	T.describe("FXMath", function()
		T.it("shake strength falls off with distance", function()
			T.eq(F.shakeStrength(0, 20, 80), 1)
			T.eq(F.shakeStrength(20, 20, 80), 1)
			T.near(F.shakeStrength(50, 20, 80), 0.5)
			T.eq(F.shakeStrength(80, 20, 80), 0)
			T.eq(F.shakeStrength(0 / 0, 20, 80), 0)
		end)
		T.it("shake decays to zero and respects max", function()
			local x, y = F.shakeOffset(1, 0, 0.4, 0.6, 1, -1)
			T.near(x, 0.6) T.near(y, -0.6)
			x, y = F.shakeOffset(1, 0.4, 0.4, 0.6, 1, 1)
			T.eq(x, 0) T.eq(y, 0)
			x = F.shakeOffset(1, 0.2, 0.4, 0.6, 5, 0)
			T.ok(x <= 0.6 * 0.25 + 1e-9)
		end)
		T.it("debris count scales down with quality and crowding, never below 2", function()
			T.eq(F.debrisCount(12, 10, 0), 12)
			T.ok(F.debrisCount(12, 1, 0) < 12)
			T.ok(F.debrisCount(12, 10, 5) < F.debrisCount(12, 10, 0))
			T.eq(F.debrisCount(12, 1, 10), 2)
		end)
		T.it("debris spreads around the circle and goes up", function()
			local seen = {}
			for i = 1, 8 do
				local vx, vy, vz = F.debrisVelocity(i, 8, 30, 40, 0.5)
				T.ok(vy > 0)
				seen[(vx > 0 and "E" or "W") .. (vz > 0 and "N" or "S")] = true
			end
			local n = 0
			for _ in pairs(seen) do n += 1 end
			T.eq(n, 4)
		end)
		T.it("ballistic step applies gravity", function()
			local _, py, _, _, vy = F.step(0, 0, 0, 0, 10, 0, 196.2, 0.1)
			T.near(vy, 10 - 19.62)
			T.near(py, (10 - 19.62) * 0.1)
		end)
	end)
end
