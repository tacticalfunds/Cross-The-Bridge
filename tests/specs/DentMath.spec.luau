return function(T, M)
	local D = M.DentMath
	local s = { DentRadius = 9, DentDepth = 1.2, DentMaxTilt = 14, DentMaxTotal = 2.5, HoleRadius = 6, HolesPerHit = 2, MaxHolesPerSection = 4, HoleHealthFraction = 0.65 }
	T.describe("DentMath", function()
		T.it("dents are deepest at the centre and zero outside the radius", function()
			local drop, tilt = D.dent(0, 0, s)
			T.near(drop, 1.2)
			T.near(tilt, 14)
			local d2 = D.dent(4.5, 0, s)
			T.ok(d2 > 0 and d2 < 1.2)
			T.eq((D.dent(9, 0, s)), 0)
			T.eq((D.dent(0 / 0, 0, s)), 0)
		end)
		T.it("accumulated drop is capped", function()
			T.near((D.dent(0, 2.0, s)), 0.5)
			T.eq((D.dent(0, 2.5, s)), 0)
		end)
		T.it("no holes while the section is healthy", function()
			local c = { { key = "a", distance = 1, holed = false } }
			T.eq(#D.pickHoles(c, 0.9, 0, s), 0)
			T.eq(#D.pickHoles(c, 0 / 0, 0, s), 0)
		end)
		T.it("holes pick nearest unholed planks within radius, capped per hit and per section", function()
			local c = {
				{ key = "far", distance = 7, holed = false },
				{ key = "b", distance = 2, holed = false },
				{ key = "gone", distance = 0.5, holed = true },
				{ key = "a", distance = 1, holed = false },
				{ key = "c", distance = 3, holed = false },
			}
			local h = D.pickHoles(c, 0.5, 0, s)
			T.eq(#h, 2)
			T.eq(h[1], "a")
			T.eq(h[2], "b")
			T.eq(#D.pickHoles(c, 0.5, 3, s), 1)
			T.eq(#D.pickHoles(c, 0.5, 4, s), 0)
		end)
	end)
end
